#!/bin/bash
# neighbouring capabilities, each really run; prints capability <TAB> works|fails <TAB> evidence
. ../env.sh; T="$OUT/cousins"; H="$PWD"; rm -rf "$T"; mkdir -p "$T"
export BLOOD_TOOLCHAIN=0.0.22 BLOOD_TOOLCHAIN_AUTO=0
say() { printf '%s\t%s\t%s\n' "$1" "$2" "$(printf %s "$3" | tr '\n\t' '  ' | sed "s|$OUT|\$OUT|g" | cut -c1-400)"; }
try() { # capability, what it shows, command: works when the command prints "ok ..."
  local got; got="$(cd "$T" && eval "$3" 2>&1 | grep -v "^ok: built")"; case "$got" in "ok "*|*$'\n'"ok "*) say "$1" works "$2: ${got##*$'\n'}" ;; *) say "$1" fails "$2: ${got:-no output}" ;; esac; }
pack() { mkdir -p "$1"; cp "$H/package.blood" "$2" "$1/"; cd "$1"; } # folder, source

cat >"$T/caller.c" <<'C'
#include <stddef.h>
#include <stdio.h>
#include "evaluate.h"
int main(void) { double c[] = {100, 102, 101, 105, 107, 106, 110, 109}, v = evaluate(c, 8); puts(v == 105 ? "ok a C program got 105" : "wrong value"); }
C
try c_export "C program linked with the plugin source built as a static library, header written by blood" \
  'pack st "$H/plugins/alpha_v1.blood" && blood build plugin --emit staticlib --emit-header ../evaluate.h -o ../liba.a >&2 && cd .. && cc caller.c liba.a -o a && ./a'
try library "shared library linked at build time" \
  'pack sh "$H/plugins/alpha_v1.blood" && blood build plugin --emit cdylib --emit-header ../evaluate.h -o ../liba.dylib >&2 && cd .. && cc caller.c liba.dylib -Wl,-rpath,. -o b && ./b'
try wasm "blood build --target wasm32-unknown-unknown, on its own" \
  'pack w1 "$H/plugins/alpha_v1.blood" && blood build plugin --emit cdylib --target wasm32-unknown-unknown -o ../a.wasm && cd .. && node "$H/../wasm_call.mjs" a.wasm'
printf '#!/bin/bash\nexec zig wasm-ld "$@"\n' >"$T/ld"; chmod +x "$T/ld"
try wasm_zigcc "the same build with the wasm-ld that zig brings, named in BLOOD_WASM_LD" \
  'pack w2 "$H/plugins/alpha_v1.blood" && BLOOD_WASM_LD="$T/ld" blood build plugin --emit cdylib --target wasm32-unknown-unknown -o ../z.wasm && cd .. && node "$H/../wasm_call.mjs" z.wasm'

# is a program that is running changed when it is built again?
mkdir -p "$T/live"; cat >"$T/live/package.blood" <<<'Package { name: "live", src: ".", entry: "live.main" }'
cat >"$T/live/live.blood" <<'B'
namespace live

@inline(never)
fn version() -> u64 { 1 }

pub fn main() fails { std.sys.IoError } {
    provide { std.sys.Host } {
        for _ in 0..200u64 {
            std.sys.Stdio.write_out("${version()}\n")?
            std.sys.Clock.sleep(std.time.millis(50))
        }
    }
}
B
live() {
  cd live && blood build live.main -o ../run >&2 || return; ../run >../run.log & local p=$!; sleep 1
  sed -i '' 's/{ 1 }/{ 2 }/' live.blood && blood build live.main -o ../run >&2; sleep 1; { kill $p; wait $p; } 2>/dev/null
  local last; last="$(tail -1 ../run.log)"; [ "$last" = 2 ] && echo "ok now runs the new version()" || echo "version() was changed and built again, the running program still answers $last"
}
try hot_code "a program built again while it runs" live
hot() { # two generations of one function, the state stays in the host
  cp -r "$H/hot" hot && cd hot && blood build app.main --export-rt -o ../hothost >&2 && blood build app.tick --emit dylib --state-type app.State -o ../g1.dylib >&2 &&
  sed -i '' 's/+= 1/+= 10/' tick.blood && blood build app.tick --emit dylib --state-type app.State -o ../g2.dylib >&2 && cd .. &&
  local got; got="$(./hothost g1.dylib g2.dylib)"; [ "$got" = "1 2 3 13 23 33 " ] && echo "ok the counter went $got" || echo "wrong: $got"
}
try alt_hot_reload "blood's hot-reload images (--emit dylib --state-type, host built with --export-rt), loaded by the host itself: +1 replaced by +10, state in std.hot" hot

cat >"$T/reader.blood" <<'B'
namespace plugin

@export("evaluate")
pub fn evaluate(closes: [f64]) -> f64 {
    provide { std.sys.SystemFs } {
        try { std.sys.Fs.read("/etc/shells")?.len().to_f64() } catch { std.sys.IoError { .. } => -1.0 }
    }
}
B
refused() { # manifest with caps: []
  pack r1 "$T/reader.blood"; local got; got="$(blood build plugin --emit cdylib -o ../r1.dylib 2>&1)" && echo "it was built: $got" || echo "ok refused: $(printf %s "$got" | head -1)"
}
try alt_sandbox_build "a plugin that reads /etc/shells, built under the host's manifest with caps: []" refused
loaded() { # the author writes his own manifest
  pack r2 "$T/reader.blood"; sed -i '' 's/caps: \[\]/caps: [.Fs]/' package.blood; blood build plugin --emit cdylib -o ../r2.dylib >&2 || return
  cd .. && mkdir -p box && mv r2.dylib box/reader.dylib; { "$OUT/host" watch box >r2.log & sleep 1; kill $!; wait $!; } 2>/dev/null
  grep -q 'reader=[1-9]' r2.log && echo "the host loaded it and it read the file: $(grep reader= r2.log)" || echo "ok stopped: $(cat r2.log)"
}
try sandbox "the same plugin, built by an author who grants himself caps: [.Fs], then dropped in" loaded
wild() { # any other bad address
  sed 's/<f64>(0)/<f64>(8)/' "$H/plugins/fault.blood" >wild.blood; pack w3 "$T/wild.blood"; blood build plugin --emit cdylib -o ../wild.dylib >&2 || return
  cd .. && mkdir -p box2 && mv wild.dylib box2/; local rc; { "$OUT/host" watch box2 >wild.log 2>&1 & sleep 2; kill $!; wait $!; rc=$?; } 2>/dev/null
  [ $rc = 143 ] && echo "ok host still running: $(head -3 wild.log)" || echo "host ended with status $rc: $(head -2 wild.log)" # 143: our own kill
}
try alt_fault_wild "a plugin that writes to address 8 instead of 0 (std.ffi only checks for null)" wild
