#!/bin/bash
# neighbouring capabilities, each really run; prints capability <TAB> works|fails <TAB> evidence
. ../env.sh; T="$OUT/cousins"; mkdir -p "$T"
say() { printf '%s\t%s\t%s\n' "$1" "$2" "$(printf %s "$3" | tr '\n\t' '  ' | sed "s|$OUT|\$OUT|g" | cut -c1-400)"; }
try() { # capability, what it shows, command: works when the command prints "ok ..."
  local got; got="$(eval "$3" 2>&1)"; case "$got" in *"ok "*) say "$1" works "$2: ${got##*$'\n'}" ;; *) say "$1" fails "$2: ${got:-no output}" ;; esac; }
O=(cc -O2 -fobjc-arc -Wall -Wextra -I. -framework Foundation)

cat >"$T/caller.c" <<'C'
#include <stdint.h>
#include <stdio.h>
double evaluate(const double *, int64_t);
int main(void) { double c[] = {100, 102, 101, 105, 107, 106, 110, 109}, v = evaluate(c, 8); puts(v == 105 ? "ok a C program got 105" : "wrong value"); }
C
cat >"$T/export.m" <<'M'
#import "plugins/alpha_v1.m"
double evaluate(const double *closes, int64_t count) { return [[PluginClass new] evaluate:closes count:count]; }
M
try c_export "a C function in Objective-C that messages alpha_v1, in a static library linked with a C program" \
  '"${O[@]}" -c "$T/export.m" -o "$T/a.o" 2>&1 | grep -v "unused during compilation"; ar rcs "$T/liba.a" "$T/a.o" && cc "$T/caller.c" "$T/liba.a" -framework Foundation -o "$T/a" && "$T/a"'
try library "shared library linked at build time" '"${O[@]}" -dynamiclib "$T/export.m" -o "$T/liba.dylib" && cc "$T/caller.c" "$T/liba.dylib" -o "$T/b" && "$T/b"'
try wasm "Apple clang --target=wasm32 on alpha_v1.m" 'cc --target=wasm32 -O2 -fobjc-arc -I. -nostdlib -Wl,--no-entry plugins/alpha_v1.m -o "$T/a.wasm" && node ../wasm_call.mjs "$T/a.wasm"'
try wasm_zigcc "the same file through zig cc, which brings its own linker" 'zig cc --target=wasm32-freestanding -O2 -I. -nostdlib -Wl,--no-entry plugins/alpha_v1.m -o "$T/z.wasm" && node ../wasm_call.mjs "$T/z.wasm"'

# a live object, its class patched by a category that arrives in a bundle: the object keeps its counter
cat >"$T/Counter.h" <<'M'
#import <Foundation/Foundation.h>
@interface Counter : NSObject { @public int n; }
- (int)step;
@end
M
cat >"$T/live.m" <<'M'
#import "Counter.h"
#import <dlfcn.h>
@implementation Counter
- (int)step { return n += 1; }
@end
int main(int argc, char **argv) {
  Counter *c = [Counter new]; for (int i = 0; i < 5; i++) [c step];
  if (argc < 2 || !dlopen(argv[1], RTLD_NOW)) { puts(dlerror()); return 1; }
  int v = [c step]; printf("%s step went from +1 to +100 on a live object: 5, then %d\n", v == 105 ? "ok" : "wrong", v);
}
M
cat >"$T/patch.m" <<'M'
#import "Counter.h"
@implementation Counter (Patch)
#pragma clang diagnostic ignored "-Wobjc-protocol-method-implementation"
- (int)step { return n += 100; }
@end
M
try hot_code "methods of a running program replaced by a category loaded at run time" \
  '"${O[@]}" -I"$T" "$T/live.m" -o "$T/live" && "${O[@]}" -I"$T" -bundle -bundle_loader "$T/live" "$T/patch.m" -o "$T/patch.bundle" && "$T/live" "$T/patch.bundle"'

plugin() { mkdir -p "$(dirname "$2")"; "${O[@]}" -bundle "-DPluginClass=$3" "$1" -o "$2"; } # source, file, class name
many() { yes "" | "$OUT/host" many "$1"; }

echo "not for plugins" >"$T/secret.txt"
cat >"$T/spy.m" <<'M'
#import "Plugin.h"
@implementation PluginClass
- (double)evaluate:(const double *)__unused closes count:(int64_t)__unused count { return [NSData dataWithContentsOfFile:@SECRET].length; }
@end
M
try sandbox "a plugin that opens a file outside its folder" \
  'mkdir -p "$T/spy"; "${O[@]}" -bundle -DPluginClass=Spy "-DSECRET=\"$T/secret.txt\"" "$T/spy.m" -o "$T/spy/spy.bundle"; n="$(many "$T/spy" | sed -n "s/^sum //p")"; [ "$n" = 0.000000 ] && echo "ok the read was refused" || echo "nothing stops it, bytes read: $n"'

# another way in: Apple's documented plug-in, a folder with an Info.plist, opened by NSBundle
cat >"$T/nsbundle.m" <<'M'
#import "Plugin.h"
#import <dlfcn.h>
int main(int argc, char **argv) {
  double c[] = {100, 102, 101, 105, 107, 106, 110, 109}, v = 0; BOOL gone = NO; if (argc < 2) return 2;
  NSBundle *b = [NSBundle bundleWithPath:@(argv[1])];
  @autoreleasepool { Class k = b.principalClass; if ([k conformsToProtocol:@protocol(Plugin)]) { id<Plugin> p = [k new]; v = [p evaluate:c count:8]; } }
  NSString *exe = b.executablePath; BOOL said = [b unload]; gone = !dlopen(exe.fileSystemRepresentation, RTLD_NOW | RTLD_NOLOAD);
  printf("%s principalClass gave %g; unload said %s, code still in the process: %s\n", v == 105 ? "ok" : "wrong", v, said ? "YES" : "NO", gone ? "no" : "yes");
}
M
try alt_nsbundle "NSBundle and its principal class, the plug-in being a folder" \
  'B="$T/Alpha.bundle/Contents"; plugin plugins/alpha_v1.m "$B/MacOS/Alpha" AlphaPrincipal &&
   printf "%s" "<plist version=\"1.0\"><dict><key>CFBundleExecutable</key><string>Alpha</string><key>CFBundleIdentifier</key><string>test.alpha</string><key>CFBundlePackageType</key><string>BNDL</string><key>NSPrincipalClass</key><string>AlphaPrincipal</string></dict></plist>" >"$B/Info.plist" &&
   "${O[@]}" "$T/nsbundle.m" -o "$T/nsbundle" && "$T/nsbundle" "$T/Alpha.bundle"'

try alt_same_class_name "two different plugins whose classes have the same name, loaded together" \
  'plugin plugins/alpha_v1.m "$T/clash/a.bundle" Same; plugin plugins/alpha_v2.m "$T/clash/b.bundle" Same; many "$T/clash" >"$T/clash.log" 2>&1
   grep -q "sum 114" "$T/clash.log" && echo "ok each answered with its own code (105 + 9), and the runtime said: $(grep -o "This may cause.*" "$T/clash.log")" || cat "$T/clash.log"'

# the same plugin linked with -dynamiclib instead of -bundle
mapped_after_cycles() { # folder of plugins
  rm -f "$T/go"; mkfifo "$T/go"; "$OUT/host" cycles "$1" <"$T/go" >"$T/log" 2>&1 & local p=$! n=0; exec 3>"$T/go"; printf '\n\n' >&3
  until grep -q 'mark c1000' "$T/log" || [ $((n += 1)) -gt 300 ]; do sleep .1; done
  n=$(lsof -p $p | grep -c "txt.*$1/"); echo >&3; exec 3>&-; wait $p; grep -q '^sum' "$T/log" || { cat "$T/log"; return; }
  [ "$n" = 0 ] && echo "ok 0 plugin files still mapped after the cycles" || echo "$n of 10 plugin files still mapped after 100 load/unload cycles"; }
try alt_unload_dylib "a plugin linked with -dynamiclib instead of -bundle, unloaded with dlclose" \
  'mkdir -p "$T/dylib"; for i in 0 1 2 3 4 5 6 7 8 9; do "${O[@]}" -dynamiclib -DPluginClass=Dylib$i plugins/alpha_v1.m -o "$T/dylib/p$i.bundle"; done; mapped_after_cycles "$T/dylib"'

try alt_other_compiler "alpha_v1 compiled by $(cd "$T" && zig cc --version 2>/dev/null | head -1) (zig cc), linked by Apple's ld, in the host built by $(cc --version | head -1)" \
  'mkdir -p "$T/zig"; S="$(xcrun --show-sdk-path)"; zig cc -c -O2 -fobjc-arc -I. -isystem "$S/usr/include" -iframework "$S/System/Library/Frameworks" -DPluginClass=Zig plugins/alpha_v1.m -o "$T/zig/z.o" &&
   "${O[@]}" -bundle "$T/zig/z.o" -o "$T/zig/z.bundle" 2>/dev/null && many "$T/zig" | grep "sum 105" && echo "ok the host got 105"'

cat >"$T/expr.m" <<'M'
#import <Foundation/Foundation.h>
int main(int argc, char **argv) {
  if (argc < 2) return 2;
  double v = [[[NSExpression expressionWithFormat:@(argv[1])] expressionValueWithObject:nil context:nil] doubleValue];
  printf("%s the text gave %g\n", v == 105 ? "ok" : "wrong", v);
}
M
try alt_nsexpression "NSExpression, a small formula language of Foundation and not Objective-C, on text given at run time" \
  '"${O[@]}" "$T/expr.m" -o "$T/expr" && "$T/expr" "average:({100, 102, 101, 105, 107, 106, 110, 109})"'
cat >"$T/js.m" <<'M'
#import <JavaScriptCore/JavaScriptCore.h>
int main(int argc, char **argv) {
  if (argc < 2) return 2;
  double v = [[[JSContext new] evaluateScript:@(argv[1])] toDouble];
  printf("%s the text gave %g\n", v == 105 ? "ok" : "wrong", v);
}
M
try alt_javascriptcore "JavaScriptCore, part of macOS: JavaScript, not Objective-C, given as text at run time" \
  '"${O[@]}" -framework JavaScriptCore "$T/js.m" -o "$T/js" && "$T/js" "[100,102,101,105,107,106,110,109].reduce((a, b) => a + b) / 8"'
