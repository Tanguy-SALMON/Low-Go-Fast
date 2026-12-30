#!/bin/bash
# neighbouring capabilities, each really run; prints capability <TAB> works|fails <TAB> evidence
. ../env.sh; T="$OUT/cousins"; mkdir -p "$T"
say() { printf '%s\t%s\t%s\n' "$1" "$2" "$(printf %s "$3" | tr '\n\t' '  ' | cut -c1-400)"; }
try() { # capability, what it shows, command: works when the command prints "ok ..."
  local got; got="$(eval "$3" 2>&1)"; case "$got" in *"ok "*) say "$1" works "$2: ok ${got##*ok }" ;; *) say "$1" fails "$2: ${got:-no output}" ;; esac; }
V="v -prod -cc cc"

cat >"$T/caller.c" <<'C'
#include <stdint.h>
#include <stdio.h>
double evaluate(const double *, int64_t);
int main(void) { double c[] = {100, 102, 101, 105, 107, 106, 110, 109}, v = evaluate(c, 8); puts(v == 105 ? "ok a C program got 105" : "wrong value"); }
C
try c_export "C program linked with an object file from v -is_o -gc none (with the default collector, libgc must be linked too)" \
  '$V -gc none -is_o -o "$T/a.o" plugins/alpha_v1.v && cc "$T/caller.c" "$T/a.o" -o "$T/a" && "$T/a"'
try library "shared library with default options, linked at build time" \
  '$V -shared -o "$T/liba.dylib" plugins/alpha_v1.v && install_name_tool -id @rpath/liba.dylib "$T/liba.dylib" 2>/dev/null; cc "$T/caller.c" "$T/liba.dylib" -Wl,-rpath,"$T" -o "$T/b" && "$T/b"'
try wasm "v -b wasm, no other tool" 'v -b wasm -prod -o "$T/a.wasm" plugins/alpha_v1.v && node ../wasm_call.mjs "$T/a.wasm"'

cat >"$T/wasm_host.v" <<'E'
module main

import math
import os
import wasm.runtime

fn main() {
	mut vm := runtime.instantiate(runtime.load(os.read_bytes(os.args[1])!)!, [], runtime.Config{})!
	at := vm.call('__v_alloc', [runtime.Value.i32(64)])![0].as_i32()
	mut bytes := []u8{}
	for c in [f64(100), 102, 101, 105, 107, 106, 110, 109] {
		for shift := 0; shift < 64; shift += 8 {
			bytes << u8(math.f64_bits(c) >> shift)
		}
	}
	vm.write_memory(u32(at), bytes)!
	v := vm.call('evaluate', [runtime.Value.i32(at), runtime.Value.i64(8)])![0].as_f64()
	println(if v == 105 { 'ok got 105' } else { 'wrong value ${v}' })
}
E
try alt_wasm_plugin "the same WebAssembly module run inside a V host by the wasm.runtime module of vlib" '$V -o "$T/wasm_host" "$T/wasm_host.v" && "$T/wasm_host" "$T/a.wasm"'

cat >"$T/eval_host.v" <<'E'
module main

import os
import v.eval

fn main() {
	// run_text takes one text, so the plugin joins the main module
	source := os.read_file(os.args[1])!.replace('module plugin', 'module main')
	mut runner := eval.create()
	runner.run_text(source + '
fn main() {
	closes := [f64(100), 102, 101, 105, 107, 106, 110, 109]
	println(evaluate(closes.data, closes.len))
}') or {
		println('ok the host is alive and saw: ${err.msg()}')
		return
	}
	println(if runner.stdout().f64() == 105 { 'ok got 105' } else { 'wrong value ' + runner.stdout() })
}
E
v -cc cc -o "$T/eval_host" "$T/eval_host.v" 2>&1 | head -3
try eval "source of alpha_v1 read at run time and interpreted in-process by v.eval" '"$T/eval_host" plugins/alpha_v1.v'
try alt_eval_panic "source of the fail plugin in v.eval" '"$T/eval_host" plugins/fail.v'

mkdir -p "$T/live" "$T/native"
cat >"$T/live/main.v" <<'E'
module main

import time

@[live]
fn step(n int) int {
	return n + 1
}

fn main() {
	unbuffer_stdout()
	mut n := 0
	for {
		n = step(n)
		println(n)
		time.sleep(100 * time.millisecond)
	}
}
E
cp "$T/live/main.v" "$T/native/main.v"
hot() { # folder: edit the source of the running program, then look for the counter going on by steps of 100000 from where it was
  "$T/$1/run" >"$T/$1/out" 2>&1 & local pid=$! i; sleep 5
  sed -i '' 's/n + 1$/n + 100000/' "$T/$1/main.v"
  for i in $(seq 60); do sleep 1; grep -q '^[0-9]\{6,\}$' "$T/$1/out" && break; done
  kill $pid; wait $pid 2>/dev/null
  awk '/^[0-9]+$/ { if ($1 == p + 100000) { print "ok step edited while running: " p " then " $1; exit } p = $1 }' "$T/$1/out"; }
try hot_code "v -live, function marked @[live], counter kept" 'v -live -cc cc -o "$T/live/run" "$T/live/main.v" && hot live'
try alt_hot_native "the same source with the native backend, v -b arm64" 'v -b arm64 -o "$T/native/run" "$T/native/main.v" && hot native'

echo "written by cousins.sh" >"$T/secret.txt"
cat >"$T/pry.v" <<'E'
module plugin

import os

@[export: 'evaluate']
pub fn evaluate(_closes &f64, _count i64) f64 {
	return f64((os.read_file(os.join_path(os.getenv('OUT'), 'cousins', 'secret.txt')) or { '' }).len)
}
E
cat >"$T/calm.v" <<'E'
module plugin

import math

struct Answer {
mut:
	value f64 = math.nan()
}

fn (mut a Answer) compute(closes &f64, count i64) {
	defer {
		if why := recover() {
			eprintln('recovered: ${why}')
		}
	}
	all := []f64{len: int(count), init: unsafe { closes[index] }}
	a.value = all[all.len] // out of bounds: panics
}

@[export: 'evaluate']
pub fn evaluate(closes &f64, count i64) f64 {
	mut a := Answer{}
	a.compute(closes, count)
	return a.value
}
E
cat >"$T/loads.c" <<'C'
// loads <library>: calls it once and prints the value; loads <library> <n>: loads n copies in turn, each closed before the next
#include <copyfile.h>
#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
int main(int argc, char **argv) {
  double c[] = {100, 102, 101, 105, 107, 106, 110, 109}, v = 0; int n = argc > 2 ? atoi(argv[2]) : 1, kept = 0; char to[2048];
  setvbuf(stdout, NULL, _IONBF, 0);
  for (int i = 1; i <= n; i++) {
    snprintf(to, sizeof to, "%s.%d", argv[1], i);
    if (copyfile(argv[1], to, NULL, COPYFILE_DATA)) return 1;
    void *lib = dlopen(to, RTLD_NOW);
    if (!lib) { puts(dlerror()); return 1; }
    v = ((double (*)(const double *, int64_t))dlsym(lib, "evaluate"))(c, 8);
    dlclose(lib); kept = dlopen(to, RTLD_NOW | RTLD_NOLOAD) != NULL; unlink(to);
    if (n > 1) printf("%d ", i);
  }
  if (n > 1) printf("\nok %d loads, last one %s after dlclose\n", n, kept ? "still there" : "gone"); else printf("value %g\n", v);
}
C
cc -O2 "$T/loads.c" -o "$T/loads"
$V -shared -o "$T/pry.dylib" "$T/pry.v"; got="$("$T/loads" "$T/pry.dylib")"
case "$got" in "value 22") say sandbox fails "a plugin read a 22 byte file of its choice with os.read_file: $got" ;; *) say sandbox works "the plugin could not read the file: $got" ;; esac
$V -shared -o "$T/calm.dylib" "$T/calm.v"
try alt_panic_caught_in_plugin "the plugin itself calls recover() in a defer block and answers NaN" \
  'got="$("$T/loads" "$T/calm.dylib" 2>&1)"; case "$got" in *recovered*"value nan"*) echo "ok $got" ;; *) echo "$got" ;; esac'

cat >"$T/churn.v" <<'E'
module plugin

@[export: 'evaluate']
pub fn evaluate(closes &f64, count i64) f64 {
	mut sum := 0.0
	for _ in 0 .. 20000 {
		all := []f64{len: 1000 + int(count), init: unsafe { closes[0] }}
		sum += all.last()
	}
	return sum / 20000
}
E
cat >"$T/threads.c" <<'C'
#include <dlfcn.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
static double (*evaluate)(const double *, int64_t);
static void *work(void *out) { double c[8] = {105}; *(double *)out = evaluate(c, 8); return NULL; }
int main(int argc, char **argv) {
  (void)argc; pthread_t t[4]; double v[4]; void *lib = dlopen(argv[1], RTLD_NOW); evaluate = (double (*)(const double *, int64_t))dlsym(lib, "evaluate");
  for (int i = 0; i < 4; i++) pthread_create(&t[i], NULL, work, &v[i]);
  int good = 0; for (int i = 0; i < 4; i++) { pthread_join(t[i], NULL); good += v[i] == 105; }
  puts(good == 4 ? "ok all four answered" : "wrong value");
}
C
cc -O2 "$T/threads.c" -o "$T/threads"; $V -shared -o "$T/churn.dylib" "$T/churn.v"
try alt_host_threads "four threads the V runtime did not start call a plugin that allocates 640 MB in all" '"$T/threads" "$T/churn.dylib"'
$V -shared -gc none -o "$T/churn_no_gc.dylib" "$T/churn.v"
try alt_host_threads_no_gc "the same with -gc none" '"$T/threads" "$T/churn_no_gc.dylib"'

limit() { # options: how many versions one host can load in its life
  $V -shared "$@" -o "$T/l.dylib" plugins/alpha_v1.v || return
  local got; got="$("$T/loads" "$T/l.dylib" 600 2>&1)"
  case "$got" in *"ok "*) echo "ok ${got##*ok }" ;; *) echo "host dead after $(printf %s "$got" | tr ' ' '\n' | grep -c '[0-9]') loads" ;; esac; }
try alt_600_loads "default options, 600 versions loaded and closed in turn" 'limit 2>/dev/null'
try alt_600_loads_no_gc "the same with -gc none" 'limit -gc none 2>/dev/null'
try alt_600_loads_no_tls "the same with -gc none and thread-local storage compiled out (-cflags -D_Thread_local=, not a V option)" 'limit -gc none -cflags -D_Thread_local= 2>/dev/null'
