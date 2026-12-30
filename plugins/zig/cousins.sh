#!/bin/bash
# neighbouring capabilities, each really run; prints capability <TAB> works|fails <TAB> evidence
. ../env.sh; T="$OUT/cousins"; mkdir -p "$T"
say() { printf '%s\t%s\t%s\n' "$1" "$2" "$(printf %s "$3" | tr '\n\t' '  ' | sed "s|$OUT|\$OUT|g" | cut -c1-400)"; }
try() { # capability, what it shows, command: works when the command prints "ok ..."
  local got; got="$(eval "$3" 2>&1)"; case "$got" in *"ok "*) say "$1" works "$2: ${got##*$'\n'}" ;; *) say "$1" fails "$2: ${got:-no output}" ;; esac; }

cat >"$T/caller.c" <<'C'
#include <stdint.h>
#include <stdio.h>
double evaluate(const double *, int64_t);
int main(void) { double c[] = {100, 102, 101, 105, 107, 106, 110, 109}, v = evaluate(c, 8); puts(v == 105 ? "ok a C program got 105" : "wrong value"); }
C
Z=(-O safe -fstrip --cache-dir "$T/cache")
try c_export "C program linked with the plugin source built as a static library" \
  'zig build-lib "${Z[@]}" plugins/alpha_v1.zig -femit-bin="$T/liba.a" && cc "$T/caller.c" "$T/liba.a" -o "$T/a" && "$T/a"'
try library "shared library linked at build time" \
  'zig build-lib "${Z[@]}" -dynamic plugins/alpha_v1.zig -femit-bin="$T/liba.dylib" && cc "$T/caller.c" "$T/liba.dylib" -o "$T/b" && "$T/b"'
try wasm "zig build-exe -target wasm32-freestanding, nothing else installed" \
  'zig build-exe "${Z[@]}" -target wasm32-freestanding -fno-entry --export=evaluate plugins/alpha_v1.zig -femit-bin="$T/a.wasm" && node ../wasm_call.mjs "$T/a.wasm"'

# nothing in the language stands between a plugin and the disk
mkdir -p "$T/nosy"
cat >"$T/nosy.zig" <<'Z'
const std = @import("std");
pub export fn evaluate(_: [*]const f64, _: i64) f64 {
    var buffer: [4096]u8 = undefined;
    const text = std.Io.Dir.cwd().readFile(std.Options.debug_io, "/etc/shells", &buffer) catch return -1;
    return @floatFromInt(text.len);
}
Z
try sandbox "a plugin that reads /etc/shells with std.Io" \
  'zig build-lib "${Z[@]}" -dynamic "$T/nosy.zig" -femit-bin="$T/nosy/p.dylib" && n="$(yes "" | "$OUT/host" many "$T/nosy" | sed -n "s/^sum //p")" && case "$n" in "") echo "no answer" ;; -1) echo "ok the read was refused" ;; *) echo "not stopped, it read $n bytes" ;; esac'

# the memory test of run.py again, on the same plugin built without thread-local variables
unload_single_threaded() {
  mkdir -p "$T/single/fleet"; ln -sf "$OUT/host" "$T/single/host"
  zig build-lib "${Z[@]}" -fsingle-threaded -dynamic plugins/alpha_v1.zig -femit-bin="$T/single.dylib" || return
  for i in $(seq 100 199); do cp "$T/single.dylib" "$T/single/fleet/p$i.dylib"; done
  python3 -B - "$PWD/.." "$T/single" <<'P'
import pathlib, sys
sys.path.insert(0, sys.argv[1])
import run
lang = run.Lang('zig'); lang.out = pathlib.Path(sys.argv[2]); lang.env['OUT'] = sys.argv[2]
r = run.cycles(lang)['memory_freed']
print('ok' if r['status'] == 'works' else 'not freed,', r['evidence'])
P
}
try alt_unload_single_threaded "same plugin, still with safety checks, built with -fsingle-threaded" unload_single_threaded

# why the host loads a copy under a new name: the same host without it
reload_without_copy() {
  mkdir -p "$T/direct"
  sed -e 's/try Io.Dir.cwd().copyFile(path, .*/_ = name;/' -e 's/copies.realPathFile(io, name,/Io.Dir.cwd().realPathFile(io, path,/' host.zig >"$T/direct.zig"
  zig build-exe "${Z[@]}" -lc "$T/direct.zig" -femit-bin="$T/direct_host" || return
  cp "$OUT/built/alpha_v1/alpha.dylib" "$T/direct/"; mkdir -p "$T/direct_out"
  OUT="$T/direct_out" "$T/direct_host" watch "$T/direct" >"$T/direct.log" 2>&1 & local p=$!
  sleep 2; cp "$OUT/built/alpha_v2/alpha.dylib" "$T/direct/.new"; mv "$T/direct/.new" "$T/direct/alpha.dylib"; sleep 2
  kill $p; wait $p 2>/dev/null
  grep -q 'alpha=9' "$T/direct.log" && echo "ok the new version answered 9" || echo "expected 9 after the replacement, the host printed: $(paste -sd'|' "$T/direct.log")"; }
try alt_reload_without_copy "default plugin replaced by rename, loaded from its own path instead of a copy" reload_without_copy

mkdir -p "$T/from_c"
try alt_plugin_written_in_c "the C plugin of this test, built by Apple clang, in the Zig host" \
  'cc -O2 -dynamiclib ../c/plugins/alpha_v1.c -o "$T/from_c/p.dylib" && yes "" | "$OUT/host" many "$T/from_c" | grep -qx "sum 105" && echo "ok the Zig host got 105"'
