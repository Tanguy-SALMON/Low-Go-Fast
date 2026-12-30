#!/bin/bash
# neighbouring capabilities, each really run; prints capability <TAB> works|fails <TAB> evidence
. ../env.sh; T="$OUT/cousins"; mkdir -p "$T"
say() { printf '%s\t%s\t%s\n' "$1" "$2" "$(printf %s "$3" | tr '\n\t' '  ' | cut -c1-400)"; }
try() { # capability, what it shows, command: works when the command prints "ok ..."
  local got; got="$(eval "$3" 2>&1)"; case "$got" in *"ok "*) say "$1" works "$2: ${got##*$'\n'}" ;; *) say "$1" fails "$2: ${got:-no output}" ;; esac; }

cat >"$T/caller.c" <<'C'
#include <stdint.h>
#include <stdio.h>
double evaluate(const double *, int64_t);
int main(void) { double c[] = {100, 102, 101, 105, 107, 106, 110, 109}, v = evaluate(c, 8); puts(v == 105 ? "ok a C program got 105" : "wrong value"); }
C
# Sweat's RawPtr is 64-bit in WebAssembly too, which ../wasm_call.mjs cannot pass: same check, with a BigInt address
cat >"$T/call64.mjs" <<'JS'
import fs from 'node:fs';
const file = fs.readFileSync(process.argv[2]), { instance } = await WebAssembly.instantiate(file), { memory, evaluate } = instance.exports;
const at = memory.buffer.byteLength; memory.grow(1);
new Float64Array(memory.buffer, at, 8).set([100, 102, 101, 105, 107, 106, 110, 109]);
const v = evaluate(BigInt(at), 8n);
console.log(v === 105 ? `ok node called the ${file.length} byte module and got 105, with a 64-bit pointer as Sweat wants` : `wrong value ${v}`);
JS
cat >"$T/peek.swt" <<'S'
use std.rt (str_ptr)

extern "C" { fn access(path: RawPtr, mode: I32) -> I32 }

export "C" fn evaluate(closes: RawPtr, count: Int) unsafe -> F64 { if access(str_ptr("/etc/hosts\0"), 4i32) == 0i32 { 1.0 } else { 0.0 } }
S
cat >"$T/cage.swt" <<'S'
use std.env (args)
use std.ffi (DynLib, null_ptr)
use std.fs (read_to_string)
use std.io (println)
use std.rt (c_call_f64)
use std.sandbox (SandboxPolicy, sandbox_apply)

fn main() unsafe io fails IoError -> Unit {
  let a = args()
  let lib = DynLib.open(a[1usize])?
  let code = lib.sym("evaluate")?
  let before = c_call_f64(code, null_ptr(), 0)
  let on = sandbox_apply(SandboxPolicy(read_root: "/usr/lib", write_root: "", max_memory_bytes: 0u64, max_processes: 0u32, allow_network: false, allow_exec: false, deny_ui_access: true))
  let after = c_call_f64(code, null_ptr(), 0)
  let host = if read_to_string("/etc/hosts").is_ok() { "still can" } else { "cannot either" }
  if on && before == 1.0 && after == 0.0 { println("ok the plugin could read /etc/hosts, then no more; the host {host}") }
  else { println("applied {on}, plugin could read: {before} before, {after} after") }
}
S
try hot_code "sweat build --dylib, the module format of std.hotreload, for this Mac" \
  'sweat build plugins/alpha_v1.swt --dylib -o "$T/hot.so" --human && echo "ok built"'
try wasm "sweat build --target wasm32" 'sweat build plugins/alpha_v1.swt --target wasm32 --release -o "$T/a.wasm" --human && node "$T/call64.mjs" "$T/a.wasm"'
try c_export "C program linked with the plugin made by make.sh" \
  'bash make.sh plugin plugins/alpha_v1.swt "$T/plugin.dylib" && cc "$T/caller.c" "$T/plugin.dylib" -Wl,-rpath,"$T" -o "$T/c" && "$T/c"'
try library "sweat build --shared for this Mac" 'sweat build plugins/alpha_v1.swt --shared --release -o "$T/liba.dylib" --human && cc "$T/caller.c" "$T/liba.dylib" -o "$T/l" && "$T/l"'
try library_ios "iOS object file, linked by Apple's tools, then marked as macOS" 'bash make.sh plugin plugins/alpha_v1.swt "$T/ios.dylib" && file -b "$T/ios.dylib" | sed "s/^/ok /"'
try sandbox "std.sandbox (Seatbelt) applied to the whole process once the plugin is loaded" \
  'bash make.sh plugin "$T/peek.swt" "$T/peek.dylib" && sweat build "$T/cage.swt" --release -o "$T/cage" --human && "$T/cage" "$T/peek.dylib"'
