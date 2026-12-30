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
try c_export "C program linked with the plugin source built as a static library" \
  'cc -O2 -c plugins/alpha_v1.c -o "$T/a.o" && ar rcs "$T/liba.a" "$T/a.o" && cc "$T/caller.c" "$T/liba.a" -o "$T/a" && "$T/a"'
try library "shared library linked at build time" 'cc -O2 -dynamiclib plugins/alpha_v1.c -o "$T/liba.dylib" && cc "$T/caller.c" "$T/liba.dylib" -o "$T/b" && "$T/b"'
try wasm "Apple clang --target=wasm32, on its own" 'cc --target=wasm32 -nostdlib -Wl,--no-entry -Wl,--export=evaluate plugins/alpha_v1.c -o "$T/a.wasm" && node ../wasm_call.mjs "$T/a.wasm"'
try wasm_zigcc "the same file through zig cc, which brings its own linker" 'zig cc --target=wasm32-freestanding -O2 -nostdlib -Wl,--no-entry -Wl,--export=evaluate plugins/alpha_v1.c -o "$T/z.wasm" && node ../wasm_call.mjs "$T/z.wasm"'
