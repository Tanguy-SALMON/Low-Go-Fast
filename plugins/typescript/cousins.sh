#!/bin/bash
# neighbouring capabilities, each really run; prints capability <TAB> works|fails <TAB> evidence
. ../env.sh; T="$OUT/cousins"; mkdir -p "$T"
say() { printf '%s\t%s\t%s\n' "$1" "$2" "$(printf %s "$3" | tr '\n\t' '  ' | cut -c1-400)"; }
try() { # capability, what it shows, command: works when the command prints "ok ..."
  local got; got="$(eval "$3" 2>&1)"; case "$got" in *"ok "*) say "$1" works "$2: ${got##*$'\n'}" ;; *) say "$1" fails "$2: ${got:-no output}" ;; esac; }
n() { node --no-warnings --expose-gc cousins.mts "$@"; }
export CLOSES="100, 102, 101, 105, 107, 106, 110, 109"

try hot_code "V8 live edit, Debugger.setScriptSource through node:inspector, on a module that keeps a counter" 'n hot_code "$T"'
try eval "TypeScript text stripped by node:module then imported as a data: URL" 'n eval'
try sandbox "plugin in a worker thread started with its own --permission flags, in a host without them" 'n sandbox "$T"'

cat >"$T/caller.c" <<C
#include <stdint.h>
#include <stdio.h>
double evaluate(const double *, int64_t);
int main(void) { double c[] = {$CLOSES}, v = evaluate(c, 8); puts(v == 105 ? "ok a C program got 105" : "wrong value"); }
C
cat >"$T/embed.cc" <<C
#include <node.h>
int main(int c, char **v) { return node::Start(c, v); }
C
N="$(dirname "$(dirname "$(command -v node)")")"
try c_export "a C++ program embedding Node, linked against the official macOS distribution" 'c++ -std=c++20 -w -I"$N/include/node" "$T/embed.cc" -L"$N/lib" -lnode -o "$T/embed" && "$T/embed" -p "\"ok embedded\""'
cat >"$T/back.c" <<C
#include <stdint.h>
double run(double (*evaluate)(const double *, int64_t)) { double c[] = {$CLOSES}; return evaluate(c, 8); }
C
try alt_c_callback "experimental node:ffi: a C library loaded by Node calls evaluate through a function pointer" 'cc -O2 -dynamiclib "$T/back.c" -o "$T/back.dylib" && n c_callback "$T/back.dylib"'
printf '{"main":"%s","mainFormat":"module","output":"%s","disableExperimentalSEAWarning":true}' "$PWD/plugins/first.mts" "$T/app" >"$T/sea.json"
try library "the only native file Node makes is an executable (node --build-sea); a C program linked against it" 'node --build-sea "$T/sea.json" >"$T/sea.log" 2>&1 || cat "$T/sea.log"; file -b "$T/app"; cc "$T/caller.c" "$T/app" -o "$T/b" && "$T/b"'
TSC=../../typescript/node_modules/.bin/tsc
[ -x "$TSC" ] && try wasm "tsc $("$TSC" --version | cut -d' ' -f2) asked for WebAssembly" '"$TSC" --ignoreConfig --target wasm --outDir "$T" plugins/alpha_v1.mts && node ../wasm_call.mjs "$T/alpha_v1.wasm"'

try alt_require "CommonJS plugins (.cts) through require(), cache entry deleted: heap kept by 1000 reloads" 'n reload "$T" cts'
try alt_import_memory "the same measure for the main mechanism, import() with a new query" 'n reload "$T" mts'
try alt_worker "each plugin in its own worker thread, the fault plugin included" 'n worker'
