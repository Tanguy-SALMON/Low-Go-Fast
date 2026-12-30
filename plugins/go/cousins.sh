#!/bin/bash
# neighbouring capabilities, each really run; prints capability <TAB> works|fails <TAB> evidence
. ../env.sh; T="$OUT/cousins"; rm -rf "$T"; mkdir -p "$T"
export GOTOOLCHAIN=local GO111MODULE=off GOFLAGS=-trimpath
say() { printf '%s\t%s\t%s\n' "$1" "$2" "$(printf %s "$3" | tr '\n\t' '  ' | cut -c1-400)"; }
try() { # capability, what it shows, command: works when the command prints "ok ..."
  local got; got="$(eval "$3" 2>&1)"; case "$got" in *"ok "*) say "$1" works "$2: ${got##*$'\n'}" ;; *) say "$1" fails "$2: ${got:-no output}" ;; esac; }
# a newer official toolchain, only if the go command has already downloaded it; its lines are left out otherwise
NEW="$(ls -d "$(go env GOMODCACHE)"/golang.org/toolchain@v0.0.1-go1.2[4-9]*.darwin-arm64 2>/dev/null | tail -1)"

# alpha_v1 as it is, plus a file that gives it a C name
mkdir -p "$T/c"; cp plugins/alpha_v1.go "$T/c"
cat >"$T/c/export.go" <<'G'
package main

// #include <stdint.h>
import "C"
import "unsafe"

//export evaluate
func evaluate(closes *C.double, count C.int64_t) C.double {
	return C.double(Evaluate(unsafe.Slice((*float64)(closes), count)))
}

func main() {}
G
cat >"$T/caller.c" <<'C'
#include <stdint.h>
#include <stdio.h>
double evaluate(const double *, int64_t);
int main(void) { double c[] = {100, 102, 101, 105, 107, 106, 110, 109}, v = evaluate((const double *)c, 8); puts(v == 105 ? "ok a C program got 105" : "wrong value"); }
C
try c_export "alpha_v1 with a //export wrapper, built as a static library (c-archive) and linked into a C program" \
  'go build -buildmode=c-archive -o "$T/liba.a" "$T"/c/*.go && cc "$T/caller.c" "$T/liba.a" -o "$T/a" && "$T/a"'
try library "the same files as a shared library (c-shared, built with -ldflags=-w)" \
  'go build -buildmode=c-shared -ldflags=-w -o "$T/libb.dylib" "$T"/c/*.go && cc "$T/caller.c" "$T/libb.dylib" -o "$T/b" && DYLD_LIBRARY_PATH="$T" "$T/b"'

# WebAssembly: Go 1.23 can only hand a function to JavaScript; from Go 1.24 on it can export one
mkdir -p "$T/js" "$T/wasi"; cp plugins/alpha_v1.go "$T/js"; cp plugins/alpha_v1.go "$T/wasi"
cat >"$T/js/main.go" <<'G'
package main

import "syscall/js"

func main() {
	js.Global().Set("evaluate", js.FuncOf(func(_ js.Value, args []js.Value) any {
		closes := make([]float64, args[0].Length())
		for i := range closes {
			closes[i] = args[0].Index(i).Float()
		}
		return Evaluate(closes)
	}))
	select {}
}
G
cat >"$T/js.cjs" <<'J'
const fs = require('fs'); require(process.argv[2]); const go = new Go(), file = process.argv[3];
WebAssembly.instantiate(fs.readFileSync(file), go.importObject).then(({ instance }) => {
  go.run(instance); const v = evaluate([100, 102, 101, 105, 107, 106, 110, 109]);
  console.log(v === 105 ? `ok node called the ${fs.statSync(file).size} byte module and got 105` : `wrong value ${v}`); process.exit(0); });
J
try wasm "$(go env GOVERSION), GOOS=js, function handed to JavaScript through syscall/js, run with Go's own wasm_exec.js" \
  'GOOS=js GOARCH=wasm go build -o "$T/js.wasm" "$T"/js/*.go && node "$T/js.cjs" "$(go env GOROOT)/misc/wasm/wasm_exec.js" "$T/js.wasm"'
if [ -n "$NEW" ]; then
  cat >"$T/wasi/main.go" <<'G'
package main

import "unsafe"

var buffer [256]float64

//go:wasmexport buffer
func bufferAt() unsafe.Pointer { return unsafe.Pointer(&buffer) }

//go:wasmexport evaluate
func evaluate(closes unsafe.Pointer, count int64) float64 {
	return Evaluate(unsafe.Slice((*float64)(closes), count))
}

func main() {}
G
  cat >"$T/wasi.mjs" <<'J'
import fs from 'node:fs'; import { WASI } from 'node:wasi';
const wasi = new WASI({ version: 'preview1' }), file = process.argv[2];
const { instance } = await WebAssembly.instantiate(fs.readFileSync(file), wasi.getImportObject());
wasi.initialize(instance); const { memory, buffer, evaluate } = instance.exports, at = buffer();
new Float64Array(memory.buffer, at, 8).set([100, 102, 101, 105, 107, 106, 110, 109]); const v = evaluate(at, 8n);
console.log(v === 105 ? `ok node called the ${fs.statSync(file).size} byte module and got 105` : `wrong value ${v}`);
J
  try wasm_export "$("$NEW/bin/go" env GOVERSION), GOOS=wasip1 -buildmode=c-shared with //go:wasmexport, run by node:wasi" \
    'GOOS=wasip1 GOARCH=wasm "$NEW/bin/go" build -buildmode=c-shared -o "$T/r.wasm" "$T"/wasi/*.go && node --no-warnings "$T/wasi.mjs" "$T/r.wasm"'
fi

# host many <folder>: what the unchanged host says about the plugins of a folder
many() { yes "" | "$OUT/host" many "$1" 2>&1 | grep -v '^mark' | sed "s|$OUT/||g; s|.*(\(chained fixups[^)]*\)).*|dlopen: \1|" | head -4; }
build() { bash ./make.sh plugin "$1" "$2"; }
got105() { local out; out="$(many "$1")"; [ "$out" = "sum 105" ] && echo "ok it loaded and returned 105" || echo "$out"; }

if [ -n "$NEW" ]; then
  mkdir "$T/newer"
  try stable_abi "plugin built with $("$NEW/bin/go" env GOVERSION), host with $(go env GOVERSION)" \
    '"$NEW/bin/go" build -buildmode=plugin -ldflags=-w -o "$T/newer/p.so" plugins/alpha_v1.go && got105 "$T/newer"'
fi
mkdir "$T/flags"
try alt_other_flags "same compiler, but the plugin imports fmt and is built without the host's -trimpath" \
  'printf "package main\nimport \"fmt\"\nfunc Evaluate(c []float64) float64 { fmt.Sprint(c); return 105 }\n" >"$T/flags.go" && GOFLAGS= go build -buildmode=plugin -ldflags=-w -o "$T/flags/p.so" "$T/flags.go" && got105 "$T/flags"'
mkdir "$T/dwarf"
try alt_debug_info "plugin built with its debug information, without -ldflags=-w" \
  'go build -buildmode=plugin -o "$T/dwarf/p.so" plugins/alpha_v1.go && got105 "$T/dwarf"'

# crashes that recover does not catch
mkdir "$T/goroutine" "$T/address"
cat >"$T/goroutine.go" <<'G'
package main

func Evaluate(closes []float64) float64 {
	done := make(chan float64)
	go func() { done <- closes[len(closes)] }()
	return <-done
}
G
cat >"$T/address.go" <<'G'
package main

import "unsafe"

func Evaluate(closes []float64) float64 {
	address := uintptr(0x123456789000)
	**(**float64)(unsafe.Pointer(&address)) = closes[0]
	return 0
}
G
survives() { build "$T/$1.go" "$T/$1/bad.so" && cp "$OUT/built/beta/beta.so" "$T/$1/" || return
  "$OUT/host" watch "$T/$1" >"$T/$1.log" 2>&1 & local p=$!; sleep 2
  if kill $p 2>/dev/null; then grep -q '^error bad' "$T/$1.log" && echo "ok $(grep '^error bad' "$T/$1.log")" || cat "$T/$1.log"
  else echo "the host died: $(grep -m2 -E '^(panic|fatal|unexpected|\[signal)' "$T/$1.log")"; fi; wait $p 2>/dev/null; }
try alt_panic_in_goroutine "index out of range in a goroutine started by the plugin" 'survives goroutine'
try alt_fault_elsewhere "write to an unmapped address other than 0, through unsafe" 'survives address'

# the same build a second time: removed then dropped again, as when going back to an earlier version
again() { mkdir "$T/again"; cp "$OUT/built/alpha_v1/alpha.so" "$T/again/"; "$OUT/host" watch "$T/again" >"$T/again.log" 2>&1 & local p=$!; sleep 1
  rm "$T/again/alpha.so"; sleep .5; cp "$OUT/built/alpha_v1/alpha.so" "$T/.again"; mv "$T/.again" "$T/again/alpha.so"; sleep 1; kill $p; wait $p 2>/dev/null
  [ "$(grep -c '^tick alpha=105' "$T/again.log")" = 2 ] && echo "ok it answered 105 again" || tail -1 "$T/again.log" | sed "s|$OUT/||g"; }
try alt_same_build_again "a plugin removed, then the very same file dropped again" again

# source text at run time: the standard library type-checks it, and only computes constants
cat >"$T/eval.go" <<'G'
package main

import (
	"fmt"
	"go/ast"
	"go/parser"
	"go/token"
	"go/types"
	"os"
)

func main() {
	source, err := os.ReadFile(os.Args[1])
	if err != nil {
		panic(err)
	}
	fset := token.NewFileSet()
	file, err := parser.ParseFile(fset, "p.go", source, 0)
	if err != nil {
		panic(err)
	}
	pkg, err := new(types.Config).Check("p", fset, []*ast.File{file}, nil)
	if err != nil {
		panic(err)
	}
	constant, _ := types.Eval(fset, pkg, token.NoPos, "6 * 7")
	call, err := types.Eval(fset, pkg, token.NoPos, "Evaluate([]float64{100, 110})")
	if call.Value != nil {
		fmt.Println("ok the call gave", call.Value)
	} else {
		fmt.Printf("6 * 7 = %v, but Evaluate(...) only has a type, %v, and no value (error: %v)\n", constant.Value, call.Type, err)
	}
}
G
try eval "go/types.Eval, the evaluator of the standard library, on the source of alpha_v1" 'go build -o "$T/eval" "$T/eval.go" && "$T/eval" plugins/alpha_v1.go'

mkdir "$T/nosy"
cat >"$T/nosy.go" <<'G'
package main

import "os"

func Evaluate([]float64) float64 {
	text, err := os.ReadFile("/etc/hosts")
	if err != nil {
		return -1
	}
	return float64(len(text))
}
G
try sandbox "a plugin that calls os.ReadFile on /etc/hosts" \
  'build "$T/nosy.go" "$T/nosy/p.so" && n="$(many "$T/nosy")" && case "$n" in "sum -1") echo "ok the read was refused" ;; sum*) echo "not stopped, the plugin read the file" ;; *) echo "$n" ;; esac'
