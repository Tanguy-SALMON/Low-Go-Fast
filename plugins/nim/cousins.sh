#!/bin/bash
# neighbouring capabilities, each really run; prints capability <TAB> works|fails <TAB> evidence
. ../env.sh; T="$OUT/cousins"; mkdir -p "$T"; HERE="$PWD"
NIMDIR="$(cd "$(dirname "$(which nim)")/.." && pwd)"
say() { printf '%s\t%s\t%s\n' "$1" "$2" "$(printf %s "$3" | tr '\n\t' '  ' | cut -c1-400)"; }
try() { # capability, what it shows, command: works when the command prints "ok ..."
  local got; got="$(eval "$3" 2>&1)"; case "$got" in *"ok "*) say "$1" works "$2: ${got##*$'\n'}" ;; *) say "$1" fails "$2: ${got:-no output}" ;; esac; }
nim_c() { local out="$1"; shift; nim c -f --hints:off --warnings:off -d:release --nimcache:"$T/nimcache/${out##*/}" -o:"$out" "$@"; }
limit() { perl -e 'alarm shift; exec @ARGV' "$@"; } # seconds, command

cat >"$T/caller.c" <<'C'
#include <stdint.h>
#include <stdio.h>
double evaluate(const double *, int64_t);
#ifdef STATIC
void NimMain(void);
#else
#define NimMain()
#endif
int main(void) { NimMain(); double c[] = {100, 102, 101, 105, 107, 106, 110, 109}, v = evaluate(c, 8); puts(v == 105 ? "ok a C program got 105" : "wrong value"); }
C
try c_export "C program linked with the plugin source built as a static library, after NimMain()" \
  'nim_c "$T/liba.a" --app:staticlib --noMain plugins/alpha_v1.nim && cc -DSTATIC "$T/caller.c" "$T/liba.a" -o "$T/a" && "$T/a"'
try library "shared library with its own runtime, linked at build time" \
  'nim_c "$T/liba.dylib" --app:lib plugins/alpha_v1.nim && cc "$T/caller.c" "$T/liba.dylib" -o "$T/b" && "$T/b"'

try wasm "nim c -d:emscripten --cpu:wasm32, the configuration Nim ships" \
  'nim_c "$T/a.wasm" --cpu:wasm32 --os:linux -d:emscripten --noMain plugins/alpha_v1.nim && node ../wasm_call.mjs "$T/a.wasm"'
printf '#!/bin/sh\nexec zig cc "$@"\n' >"$T/zigcc"; chmod +x "$T/zigcc"
try wasm_zigcc "the same file with zig cc as the C compiler of Nim, target wasm32-wasi" \
  'nim_c "$T/z.wasm" --cpu:wasm32 --os:any --threads:off -d:useMalloc -d:noSignalHandler --noMain --cc:clang --clang.path:"$T" --clang.exe:zigcc --clang.linkerexe:zigcc \
    --passC:--target=wasm32-wasi --passL:"-s --target=wasm32-wasi -mexec-model=reactor -Wl,--export=evaluate" plugins/alpha_v1.nim && node ../wasm_call.mjs "$T/z.wasm"'

hot() { # a running program, its module rebuilt under it; it answers v2 and has kept its counter
  local H="$T/hot"; rm -rf "$H"; mkdir -p "$H"; cp cousins/hot_app.nim "$H/"
  logic() { printf 'var calls = 0\nproc step*(): string = (inc calls; "%s call " & $calls)\n' "$1" >"$H/hot_logic.nim"; }
  build() { nim c --hints:off --warnings:off -d:release --hotCodeReloading:on --passL:-rpath --passL:@executable_path --nimcache:"$H/nimcache" -o:"$H/app" "$H/hot_app.nim"; }
  nim_c "$H/libnimrtl.dylib" "$NIMDIR/lib/nimrtl.nim" && nim_c "$H/libnimhcr.dylib" "$NIMDIR/lib/nimhcr.nim" && logic v1 && build || return
  mkfifo "$H/go"; "$H/app" <"$H/go" >"$H/log" 2>&1 & exec 3>"$H/go"
  for _ in $(seq 150); do grep -q 'v1 call 2' "$H/log" && break; sleep .2; done
  logic v2; build; echo >&3; exec 3>&-; wait
  grep -q '^v1 call 2' "$H/log" && cat "$H/log" || echo "the first version was never seen running: $(tr '\n' '|' <"$H/log")"
}
try hot_code "module rebuilt with --hotCodeReloading:on while the program runs, then performCodeReload()" hot

try eval "alpha_v1.nim read as text and run by the Nim VM inside the process; the program embeds the compiler as a library" \
  'nim_c "$T/eval" --path:"$NIMDIR" cousins/eval.nim && got="$("$T/eval" "$NIMDIR/lib" <plugins/alpha_v1.nim)" && { [ "$got" = "value 105.0" ] && echo "ok $(($(stat -f %z "$T/eval") / 1024)) KB program got 105" || echo "$got"; }'

# one odd plugin, watched for a moment by the ordinary host; prints what the host printed
watched() { rm -rf "$T/w"; mkdir "$T/w"; cp "$1" "$T/w/x.dylib"; limit 3 "${2:-$OUT/host}" watch "$T/w" 2>&1; }
plugin() { nim_c "$1" --app:lib --passL:-dead_strip "${@:2}"; }
echo secret >"$T/secret.txt"
printf 'proc evaluate*(closes: openArray[float]): float {.exportc, dynlib, cdecl.} = readFile("%s").len.float\n' "$T/secret.txt" >"$T/reader.nim"
reader() { plugin "$T/reader.dylib" -d:useNimRtl "$T/reader.nim" && watched "$T/reader.dylib" | grep -q 'x=7' && echo "the plugin read a 7 byte file the host never gave it" || echo "ok not read"; } # 7: the length of the file
try sandbox "plugin calling readFile" reader
{ cat plugins/alpha_v1.nim | sed 's/^  result \/=.*/  result = staticRead("SECRET").len.float/' | sed "s|SECRET|$T/secret.txt|"; } >"$T/static_reader.nim"
vm_reader() { local got; got="$("$T/eval" "$NIMDIR/lib" <"$T/static_reader.nim")"; case "$got" in refused*) echo "ok $got" ;; *) echo "staticRead inside the VM returned the file: $got" ;; esac; }
try alt_vm_sandbox "the same question for source run by the embedded VM" vm_reader

own() { plugin "$T/own.dylib" plugins/fail.nim && watched "$T/own.dylib" | grep -E '^(tick|error)' | sed 's/^error/ok error/;s/^tick x=/the exception never reached the host, which read the value /' | head -1; }
try alt_own_runtime_error "fail.nim built without -d:useNimRtl, so with its own copy of the runtime" own
printf 'var n {.threadvar.}: int\nproc evaluate*(closes: openArray[float]): float {.exportc, dynlib, cdecl.} = (inc n; 1.0)\n' >"$T/tv1.nim"; sed 's/1\.0/2.0/' "$T/tv1.nim" >"$T/tv2.nim"
threadvar() { plugin "$T/tv1.dylib" -d:useNimRtl "$T/tv1.nim" && plugin "$T/tv2.dylib" -d:useNimRtl "$T/tv2.nim" || return
  rm -rf "$T/w"; mkdir "$T/w"; cp "$T/tv1.dylib" "$T/w/x.dylib"
  limit 6 "$OUT/host" watch "$T/w" >"$T/tv.log" 2>&1 & sleep 2; cp "$T/tv2.dylib" "$T/w/.new"; mv "$T/w/.new" "$T/w/x.dylib"; wait
  grep -q 'x=2' "$T/tv.log" && echo "ok replaced" || echo "file replaced, host still runs the old code: $(grep -E '^(load|tick)' "$T/tv.log" | tr '\n' '|')"; }
try alt_threadvar_replace "plugin with a {.threadvar.} of its own, replaced under the same name" threadvar
segv() { nim_c "$T/host_segfaults" -d:useNimRtl --passL:-rpath --passL:"$OUT" --import:std/segfaults host.nim && watched "$OUT/built/fault/fault.dylib" "$T/host_segfaults" >"$T/segv.log"; local rc=$?
  grep '^error x' "$T/segv.log" | sed 's/^/ok /' | grep . || echo "no error line, host ended with status $rc: $(tr '\n' '|' <"$T/segv.log" | cut -c1-150)"; }
# run it through run.py: with a crash handler inherited from a desktop app the faulty call hangs instead (status 142, the time limit)
try alt_segfaults_module "host built with std/segfaults, the module that turns a fault into NilAccessDefect" segv
