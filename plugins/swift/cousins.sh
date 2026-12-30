#!/bin/bash
# neighbouring capabilities, each really run; prints capability <TAB> works|fails <TAB> evidence
. ../env.sh; T="$OUT/cousins"; mkdir -p "$T"
say() { printf '%s\t%s\t%s\n' "$1" "$2" "$(printf %s "$3" | tr '\n\t' '  ' | sed "s|$OUT|\$OUT|g" | cut -c1-400)"; }
try() { # capability, what it shows, command: works when the last line printed starts with "ok", so that quoted source in a compiler error never counts
  local got; got="$(eval "$3" 2>&1)"; case "${got##*$'\n'}" in "ok "*) say "$1" works "$2: ${got##*$'\n'}" ;; *) say "$1" fails "$2: ${got:-no output}" ;; esac; }
LIB=(swiftc -O -swift-version 6 -parse-as-library -emit-library)

cat >"$T/caller.c" <<'C'
#include <stdint.h>
#include <stdio.h>
double evaluate(const double *, int64_t);
int main(void) { double c[] = {100, 102, 101, 105, 107, 106, 110, 109}, v = evaluate(c, 8); puts(v == 105 ? "ok a C program got 105" : "wrong value"); }
C
try c_export "C program linked with the plugin source built as a static library" \
  '"${LIB[@]}" -static plugins/alpha_v1.swift -o "$T/liba.a" && cc "$T/caller.c" "$T/liba.a" -L"$(xcrun --show-sdk-path)/usr/lib/swift" -o "$T/a" && "$T/a"'
try library "shared library linked at build time" '"${LIB[@]}" plugins/alpha_v1.swift -o "$T/liba.dylib" && cc "$T/caller.c" "$T/liba.dylib" -o "$T/b" && "$T/b"'
try wasm "Xcode's swiftc in Embedded mode for wasm32, no WebAssembly SDK installed" \
  'swiftc -target wasm32-unknown-none-wasm -enable-experimental-feature Embedded -wmo -O -parse-as-library -Xclang-linker -nostdlib -Xlinker --no-entry -Xlinker --export=evaluate plugins/alpha_v1.swift -o "$T/a.wasm" && node ../wasm_call.mjs "$T/a.wasm"'

# a running program whose dynamic function is replaced by a library that arrives later; the counter stays
cat >"$T/live.swift" <<'S'
import Darwin
nonisolated(unsafe) public var count = 0
public dynamic func step() { count += 1 }
@main struct Live {
  static func main() {
    for _ in 0..<5 { step() }
    guard dlopen(CommandLine.arguments[1], RTLD_NOW) != nil else { print(String(cString: dlerror())); return }
    step(); print(count == 105 ? "ok" : "wrong", "step() went from +1 to +100 while running: 5, then \(count)")
  }
}
S
cat >"$T/patch.swift" <<'S'
import Live
@_dynamicReplacement(for: step()) public func newStep() { count += 100 }
S
try hot_code "functions marked dynamic, replaced through the unofficial @_dynamicReplacement attribute" \
  'swiftc -O -parse-as-library -module-name Live -emit-module-path "$T/Live.swiftmodule" -emit-executable "$T/live.swift" -Xlinker -export_dynamic -o "$T/live" &&
   swiftc -O -parse-as-library -module-name Patch -I"$T" -emit-library "$T/patch.swift" -Xlinker -undefined -Xlinker dynamic_lookup -o "$T/patch.dylib" && "$T/live" "$T/patch.dylib"'

many() { yes "" 2>/dev/null | "$OUT/host" many "$1"; }
echo "not for plugins" >"$T/secret.txt"
cat >"$T/spy.swift" <<S
import Foundation
@c public func evaluate(_ closes: UnsafePointer<Double>, _ count: Int64) -> Double { Double(FileManager.default.contents(atPath: "$T/secret.txt")?.count ?? 0) }
S
try sandbox "a plugin that opens a file outside its folder" \
  'mkdir -p "$T/spy"; "${LIB[@]}" "$T/spy.swift" -o "$T/spy/spy.dylib"; n="$(many "$T/spy" | sed -n "s/^sum //p")"; [ "$n" = 0.000000 ] && echo "ok the read was refused" || echo "nothing stops it, bytes read: $n"'

# another way in: a Swift protocol in a library that host and plugin share, so that thrown errors can cross
cat >"$T/Contract.swift" <<'S'
public protocol Strategy { init(); func evaluate(_ closes: [Double]) throws -> Double }
S
cat >"$T/Thrower.swift" <<'S'
import Contract
struct NotEnough: Error { let wanted: Int }
struct Thrower: Strategy { func evaluate(_ closes: [Double]) throws -> Double { if closes.count < 9 { throw NotEnough(wanted: 9) }; return closes[8] } }
@_cdecl("strategy") public func strategy(_ slot: UnsafeMutableRawPointer) { slot.assumingMemoryBound(to: (any Strategy.Type)?.self).pointee = Thrower.self }
S
cat >"$T/catcher.swift" <<'S'
import Contract
import Darwin
var type: (any Strategy.Type)?
guard let lib = dlopen(CommandLine.arguments[1], RTLD_NOW), let symbol = dlsym(lib, "strategy") else { print(String(cString: dlerror())); exit(1) }
withUnsafeMutablePointer(to: &type) { unsafeBitCast(symbol, to: (@convention(c) (UnsafeMutableRawPointer) -> Void).self)($0) }
let plugin = type!.init()
do { print("no error, got", try plugin.evaluate([100, 102, 101, 105, 107, 106, 110, 109])) } catch { print("ok the host caught \(error) and went on:", try plugin.evaluate((1...9).map(Double.init))) }
S
try alt_protocol_throws "plugin and host share a Swift protocol, built with library evolution, and the plugin throws" \
  '(cd "$T" && swiftc -O -parse-as-library -module-name Contract -enable-library-evolution -emit-module -emit-library Contract.swift -Xlinker -install_name -Xlinker @rpath/libContract.dylib -o libContract.dylib &&
    swiftc -O -parse-as-library -emit-library Thrower.swift -I. -L. -lContract -o Thrower.dylib && swiftc -O catcher.swift -I. -L. -lContract -Xlinker -rpath -Xlinker "$T" -o catcher && ./catcher Thrower.dylib)'

# why nothing is unloaded: every Swift library carries an Objective-C section. The linker can rename it away.
R=(); for s in __DATA __DATA_CONST; do R+=(-Xlinker -rename_section -Xlinker $s -Xlinker __objc_imageinfo -Xlinker $s -Xlinker __imageinfo); done
mapped_after_cycles() { # folder of plugins
  rm -f "$T/go"; mkfifo "$T/go"; "$OUT/host" cycles "$1" <"$T/go" >"$T/log" 2>&1 & local p=$! n=0; exec 3>"$T/go"; printf '\n\n' >&3
  until grep -q 'mark c1000' "$T/log" || [ $((n += 1)) -gt 600 ]; do sleep .1; done
  n=$(lsof -p $p | grep -c "txt.*/plugcopy/"); echo >&3; exec 3>&-; wait $p; grep -q '^sum' "$T/log" || { cat "$T/log"; return; }
  [ "$n" = 0 ] && echo "ok 0 plugin files still mapped after 110 load/unload cycles" || echo "$n plugin files still mapped after 110 load/unload cycles"; }
try alt_unload_renamed "alpha_v1 with its section __objc_imageinfo renamed by the linker" \
  'mkdir -p "$T/ren"; for i in 0 1 2 3 4 5 6 7 8 9; do "${LIB[@]}" "${R[@]}" plugins/alpha_v1.swift -o "$T/ren/p$i.dylib"; done; mapped_after_cycles "$T/ren"'

cat >"$T/rich.swift" <<'S'
protocol Strategy { func value(_ c: [Double]) -> Double }
final class Mean<T>: Strategy { var tag: [T] = []; func value(_ c: [Double]) -> Double { c.reduce(0, +) / Double(c.count) } }
struct Note: Hashable { var n = 0 }
@c public func evaluate(_ closes: UnsafePointer<Double>, _ count: Int64) -> Double {
  let bag: [Note: Any] = [Note(): Mean<Note>()]
  guard let mean = bag[Note()] as? any Strategy else { return -1 }
  return mean.value(Array(UnsafeBufferPointer(start: closes, count: Int(count))))
}
S
cat >"$T/after.swift" <<'S'
import Darwin
setvbuf(stdout, nil, _IONBF, 0)
for _ in 0..<50 {
  let lib = dlopen(CommandLine.arguments[1], RTLD_NOW)!, evaluate = unsafeBitCast(dlsym(lib, "evaluate")!, to: (@convention(c) (UnsafePointer<Double>, Int64) -> Double).self)
  guard evaluate([100, 110], 2) == 105 else { print("wrong value"); exit(1) }
  dlclose(lib)
}
print("ok 50 cycles, still in the process:", dlopen(CommandLine.arguments[1], RTLD_NOW | RTLD_NOLOAD) != nil)
S
try alt_unload_renamed_types "the same trick on a plugin with a generic class and a protocol" \
  'swiftc -O "$T/after.swift" -o "$T/after" && "${LIB[@]}" "${R[@]}" "$T/rich.swift" -o "$T/rich.dylib" && { "$T/after" "$T/rich.dylib"; c=$?; [ $c -gt 128 ] && echo "the process died, signal $((c - 128))"; }'
