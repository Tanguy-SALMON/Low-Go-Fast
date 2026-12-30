#!/bin/bash
# neighbouring capabilities, each really run; prints capability <TAB> works|fails <TAB> evidence
. ../env.sh; T="$OUT/cousins"; mkdir -p "$T"
say() { printf '%s\t%s\t%s\n' "$1" "$2" "$(printf %s "$3" | tr '\n\t' '  ' | sed "s|$OUT|\$OUT|g" | cut -c1-400)"; }
try() { # capability, what it shows, command: works when the command prints "ok ..."
  local got; got="$(eval "$3" 2>&1)"; case "$got" in *"ok "*) say "$1" works "$2: ${got##*$'\n'}" ;; *) say "$1" fails "$2: ${got:-no output}" ;; esac; }
dll() { odin build "$1" -file -build-mode:dll -o:speed -out:"$2" "${@:3}"; }

cat >"$T/caller.c" <<'C'
#include <stdint.h>
#include <stdio.h>
double evaluate(const double *, int64_t);
int main(void) { double c[] = {100, 102, 101, 105, 107, 106, 110, 109}, v = evaluate(c, 8); puts(v == 105 ? "ok a C program got 105" : "wrong value"); }
C
try c_export "C program linked with the plugin source built as a static library (-build-mode:static -no-entry-point)" \
  'odin build plugins/alpha_v1.odin -file -build-mode:static -no-entry-point -o:speed -out:"$T/liba.a" && cc "$T/caller.c" "$T/liba.a" -o "$T/a" && "$T/a"'
try library "shared library (-build-mode:dll) linked at build time" 'dll plugins/alpha_v1.odin "$T/liba.dylib" && cc "$T/caller.c" "$T/liba.dylib" -o "$T/b" && "$T/b"'

wasm() { odin build plugins/alpha_v1.odin -file -target:freestanding_wasm32 -no-entry-point -o:speed -out:"$1" && node ../wasm_call.mjs "$1"; }
try wasm "odin -target:freestanding_wasm32, on its own" 'wasm "$T/a.wasm"'
mkdir -p "$T/bin"; printf '#!/bin/sh\nexec zig wasm-ld "$@"\n' >"$T/bin/wasm-ld"; chmod +x "$T/bin/wasm-ld"
try wasm_zigld "the same command with the linker of the Zig toolchain in the place of wasm-ld" 'PATH="$T/bin:$PATH" wasm "$T/z.wasm"'

# Odin's runtime has thread-local variables, so macOS keeps every plugin; one build flag removes them
mkdir -p "$T/notls"; dll plugins/alpha_v1.odin "$T/notls.dylib" -no-thread-local
for i in $(seq 100 199); do cp "$T/notls.dylib" "$T/notls/p$i.dylib"; done
mapped_after_cycles() { # folder of 100 plugins
  rm -f "$T/go"; mkfifo "$T/go"; "$OUT/host" cycles "$1" <"$T/go" >"$T/log" & local p=$! n=0; exec 3>"$T/go"; echo >&3
  until grep -q 'mark c100$' "$T/log" || [ $((n += 1)) -gt 600 ]; do sleep .1; done; echo >&3
  until grep -q 'mark c1000' "$T/log" || [ $((n += 1)) -gt 600 ]; do sleep .1; done
  grep -q 'mark c1000' "$T/log" || { echo "no answer from the host"; kill $p; return; }
  n=$(lsof -p $p | grep -c "txt.*$1/"); echo >&3; exec 3>&-; wait $p
  [ "$n" = 0 ] && echo "ok 0 of 100 plugin files still mapped after 1000 load/unload cycles" || echo "$n of 100 plugin files still mapped after 1000 load/unload cycles"; }
try alt_unload_no_thread_local "alpha_v1 built with -no-thread-local" 'mapped_after_cycles "$T/notls"'

# the same host loading a plugin from its own path, without the private copy
sed 's/= load_copy(f.fullpath)/= load_direct(f.fullpath)/' host.odin >"$T/direct.odin"
echo 'load_direct :: proc(path: string) -> (lib: dynlib.Library, fn: Evaluate, err: os.Error) { lib, fn = load(path); return }' >>"$T/direct.odin"
odin build "$T/direct.odin" -file -o:speed -out:"$T/direct_host"
reload_direct() { # folder, then build flags
  mkdir -p "$1"; dll plugins/alpha_v1.odin "$1/alpha.dylib" "${@:2}"; dll plugins/alpha_v2.odin "$1.next.dylib" "${@:2}" || return
  "$T/direct_host" watch "$1" >"$1.log" 2>&1 & local p=$!
  sleep 1; mv "$1.next.dylib" "$1/alpha.dylib"; sleep 1; kill $p; wait $p 2>/dev/null
  grep -q 'alpha=9' "$1.log" && echo "ok the new version answered 9" || echo "expected 9 after the replacement, the host printed: $(paste -sd'|' "$1.log")"; }
try alt_reload_without_copy "default build, replaced by rename and loaded from its own path instead of a private copy" 'reload_direct "$T/direct"'
try alt_reload_without_copy_no_thread_local "the same with -no-thread-local" 'reload_direct "$T/direct_notls" -no-thread-local'

# Odin to Odin: the plugin runs with the host's context, so its failed checks call a procedure of the host, which must not return
cat >"$T/hook_plugin.odin" <<'O'
package plugin

@(export)
evaluate :: proc(closes: []f64) -> f64 { return closes[len(closes)] }
O
cat >"$T/hook_host.odin" <<'O'
package host

import "base:runtime"
import "core:dynlib"
import "core:fmt"
import "core:os"
import "core:sys/posix"

evaluate: proc(closes: []f64) -> f64
seen: [256]u8

give_up :: proc(prefix, message: string, loc: runtime.Source_Code_Location) -> ! {
	fmt.bprint(seen[:], prefix, message, sep = ": ")
	posix.pthread_exit(nil)
}
run :: proc "c" (_: rawptr) -> rawptr {
	context = runtime.default_context()
	context.assertion_failure_proc = give_up
	closes := [?]f64{100, 102, 101}
	evaluate(closes[:])
	return rawptr(uintptr(1))
}
main :: proc() {
	lib, _ := dynlib.load_library(os.args[1])
	evaluate = auto_cast dynlib.symbol_address(lib, "evaluate")
	thread: posix.pthread_t
	result: rawptr = rawptr(uintptr(1))
	posix.pthread_create(&thread, nil, run, nil)
	posix.pthread_join(thread, &result)
	fmt.println("ok" if result == nil else "wrong", "the host goes on after:", cstring(raw_data(seen[:])))
}
O
try alt_panic_hook "Odin calling convention, the host sets context.assertion_failure_proc and ends the thread that called the plugin (what the plugin held is not released)" \
  'dll "$T/hook_plugin.odin" "$T/hook.dylib" && odin build "$T/hook_host.odin" -file -o:speed -out:"$T/hook_host" && "$T/hook_host" "$T/hook.dylib"'

# nothing in the language stands between a plugin and the disk
mkdir -p "$T/nosy"
cat >"$T/nosy.odin" <<'O'
package plugin

import "base:runtime"
import "core:os"

@(export)
evaluate :: proc "c" (closes: [^]f64, count: i64) -> f64 {
	context = runtime.default_context()
	text, err := os.read_entire_file("/etc/shells", context.allocator)
	defer delete(text)
	return -1 if err != nil else f64(len(text))
}
O
try sandbox "a plugin that calls os.read_entire_file on /etc/shells" \
  'dll "$T/nosy.odin" "$T/nosy/p.dylib" && n="$(yes "" | "$OUT/host" many "$T/nosy" | sed -n "s/^sum //p")" && case "$n" in -1*) echo "ok the read was refused" ;; "") echo "no answer" ;; *) echo "not stopped, it read ${n%.*} bytes" ;; esac'
