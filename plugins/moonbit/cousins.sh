#!/bin/bash
# neighbouring capabilities, each really run; prints capability <TAB> works|fails <TAB> evidence
. ../env.sh; T="$OUT/cousins"; rm -rf "$T"; mkdir -p "$T"
say() { printf '%s\t%s\t%s\n' "$1" "$2" "$(printf %s "$3" | tr '\n\t' '  ' | cut -c1-400)"; }
try() { # capability, what it shows, command: works when the command prints "ok ..."
  local got; got="$(eval "$3" 2>&1)"; case "$got" in *"ok "*) say "$1" works "$2: ${got##*$'\n'}" ;; *) say "$1" fails "$2: ${got:-no output}" ;; esac; }
plugin() { bash ./make.sh plugin "$1" "$2"; }
build() { # <module copy> <package> <target>: moon is silent unless it fails
  local log; log="$(MOONBIT_ALLOCATOR=system moon -C "$1" build --release --target "$3" "$2" 2>&1)" || { echo "$log" | grep -v '^ *$' | tail -8; return 1; }; }
many() { yes "" | "$OUT/host" many "$1" 2>&1 | grep -v '^mark'; } # what the unchanged host gets from a folder

# alpha_v1 as it is, in its own copy of the module
mkdir "$T/lib"; cp -R moon.mod plugin "$T/lib"; cp plugins/alpha_v1.mbt "$T/lib/plugin/evaluate.mbt"
A="$T/lib/_build/native/release/build/plugin/plugin.a"
cat >"$T/caller.c" <<'C'
#include "moonbit.h"
#include <stdio.h>
double evaluate(double *);
int main(void) {
  double c[] = {100, 102, 101, 105, 107, 106, 110, 109};
  moonbit_init();
  double *closes = moonbit_make_double_array(8, 0); // a MoonBit array: its length sits in front of the values
  for (int i = 0; i < 8; i++) closes[i] = c[i];
  puts(evaluate(closes) == 105 ? "ok a C program got 105" : "wrong value");
}
C
try c_export "C program linked with the static library moon builds; it calls moonbit_init, then passes an array made by MoonBit's runtime" \
  'build "$T/lib" plugin native && cc -I "$MOON_HOME/include" "$T/caller.c" "$A" -lm -o "$T/a" && "$T/a"'
try library "the same static library turned into a shared one by the C linker (moon itself only builds the static one)" \
  'cc -dynamiclib -Wl,-all_load "$A" -o "$T/liba.dylib" && cc -I "$MOON_HOME/include" "$T/caller.c" "$T/liba.dylib" -o "$T/b" && "$T/b"'

# WebAssembly: the caller cannot build a MoonBit array, so the module exports two helpers next to evaluate
cat >"$T/lib/plugin/array.mbt" <<'M'
///|
#export_name("make")
pub fn make(count : Int) -> FixedArray[Double] {
  FixedArray::make(count, 0.0)
}

///|
#export_name("set")
#borrow(closes)
pub fn set(closes : FixedArray[Double], index : Int, close : Double) -> Unit {
  closes[index] = close
}
M
cat >"$T/call.mjs" <<'J'
import fs from 'node:fs'; const file = process.argv[2];
const { instance: { exports: { make, set, evaluate } } } = await WebAssembly.instantiate(fs.readFileSync(file));
const closes = make(8); [100, 102, 101, 105, 107, 106, 110, 109].forEach((v, i) => set(closes, i, v)); const v = evaluate(closes);
console.log(v === 105 ? `ok node called the ${fs.statSync(file).size} byte module and got 105` : `wrong value ${v}`);
J
for t in wasm wasm-gc; do
  try "${t/-/_}" "moon build --target $t, no import needed" 'build "$T/lib" plugin $t && node "$T/call.mjs" "$T/lib/_build/$t/release/build/plugin/plugin.wasm"'
done

# can the language stop a plugin from reading a file?
cat >"$T/reads.mbt" <<'M'
///|
#borrow(path)
extern "C" fn open(path : Bytes, flags : Int) -> Int = "open"

///|
#borrow(buffer)
extern "C" fn read(file : Int, buffer : FixedArray[Byte], size : UInt64) -> Int64 = "read"

///|
#export_name("evaluate")
#borrow(_closes)
pub fn evaluate(_closes : FixedArray[Double]) -> Double {
  read(open(b"/etc/shells\x00", 0), FixedArray::make(4096, b'\x00'), 4096).to_double()
}
M
mkdir "$T/reads"
try sandbox "a native plugin that opens /etc/shells" \
  'plugin "$T/reads.mbt" "$T/reads/p.dylib" && many "$T/reads" | sed "s/^sum \(.*\)/not stopped, it read \1 bytes/"'
script() { # <permission line>
  printf -- '---\nimport { "moonbitlang/core/async", "moonbitlang/core/async/fs" }\n%s\n---\nasync fn main {\n  println("read \\{@fs.read_text("/etc/shells").length()}")\n}\n' "$1"; }
script "" >"$T/free.mbtx"; script "permission()" >"$T/boxed.mbtx"
boxed() {
  local free box; free="$(moon run --target wasm "$T/free.mbtx" 2>/dev/null)"; box="$(moon run --target wasm "$T/boxed.mbtx" 2>&1)"
  case "$free/$box" in "read "*/*"read "[0-9]*) echo "not stopped: $box" ;; "read "*/*"Permission denied"*) echo "ok without the policy it $free characters, with it: Permission denied" ;; *) echo "$free / $box" ;; esac; }
try alt_sandbox_wasm "a script built to WebAssembly and run by moonrun, a separate process, under an empty permission()" boxed

# can the host catch an error that the plugin raises?
cat >"$T/raise.mbt" <<'M'
///|
#export_name("evaluate")
#borrow(closes)
pub fn evaluate(closes : FixedArray[Double]) -> Double raise {
  fail("no value for \{closes.length()} closes")
}
M
mkdir "$T/err"; cp -R moon.mod host "$T/err"; rm "$T/err/host/main.mbt"
sed -i '' 's/-> Double\]$/-> Double raise]/' "$T/err/host/plugin.mbt"
printf 'import { "moonbitlang/core/cmp", "moonbitlang/core/encoding/utf8", "moonbitlang/core/env" }\npkgtype(kind: "executable")\n' >"$T/err/host/moon.pkg"
cat >"$T/err/host/main.mbt" <<'M'
///|
fn main {
  let mut failure = 0
  let mut load_error = 0
  for _ in 0..<1000 {
    let plugin = Plugin::load(@env.args()[1]) catch { _ => abort("not loaded") }
    try (plugin.evaluate)([100, 102]) catch {
      Failure(_) => failure += 1
      LoadError(_) => load_error += 1
      _ => ()
    } noraise {
      _ => abort("no error")
    }
    plugin.unload()
  }
  println(
    "ok 1000 of 1000 errors caught, the host went on; the plugin raised Failure, the host saw Failure \{failure} times and its own LoadError \{load_error} times",
  )
}
M
try alt_raised_error "contract changed to '-> Double raise', the plugin raises instead of panicking, host and plugin from the same compiler" \
  'plugin "$T/raise.mbt" "$T/raise.dylib" && build "$T/err" host native && "$T/err/_build/native/release/build/host/host.exe" "$T/raise.dylib"'

# the default allocator, mimalloc, has a thread-local variable
replaced() {
  local box="$T/box" log="$T/box.log" pid; mkdir "$box"
  ALLOCATOR=mimalloc plugin plugins/alpha_v1.mbt "$box/alpha.dylib" && ALLOCATOR=mimalloc plugin plugins/alpha_v2.mbt "$box/.new" || return
  "$OUT/host" watch "$box" >"$log" & pid=$!
  for _ in $(seq 100); do grep -q ready "$log" && break; sleep .1; done
  mv "$box/.new" "$box/alpha.dylib"
  for _ in $(seq 100); do [ "$(grep -c '^load alpha' "$log")" = 2 ] && break; sleep .1; done
  sleep .5; kill $pid; wait $pid 2>/dev/null
  grep -q 'tick alpha=9$' "$log" && echo "ok the new version answered" || echo "the old version still answers: $(paste -sd'|' "$log")"; }
try alt_default_allocator "alpha replaced under the same name, both versions built with moon's default allocator" replaced

# what a plugin keeps in a top-level value
cat >"$T/table.mbt" <<'M'
///|
let table : FixedArray[Double] = FixedArray::make(12800, 1.5)

///|
#export_name("evaluate")
#borrow(closes)
pub fn evaluate(closes : FixedArray[Double]) -> Double {
  table[closes.length()]
}
M
peak() { # <plugin>: peak memory in MB of 1010 load/unload cycles
  local d; d="$(mktemp -d "$T/peak.XXXX")"; for i in $(seq 100 199); do cp "$1" "$d/p$i.dylib"; done
  yes "" | /usr/bin/time -l "$OUT/host" cycles "$d" 2>&1 | awk '/peak memory footprint/ { print int($1 / 1048576) }'; }
globals() {
  plugin "$T/table.mbt" "$T/table.dylib" || return
  local with without; with="$(peak "$T/table.dylib")"; without="$(peak "$OUT/built/alpha_v1/alpha.dylib")"
  [ "$with" -lt $((without + 20)) ] && echo "ok given back" || echo "peak of $with MB after 1010 load/unload cycles, against $without MB for alpha_v1"; }
try alt_top_level_values "a plugin that keeps a 100 KB array in a top-level value: is it given back at unload?" globals
