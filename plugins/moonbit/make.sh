#!/bin/bash
# see ../SPEC.md; run through ../run.py, which sets OUT
set -eu; . ../env.sh
# moon's default allocator, mimalloc, has a thread-local variable, and macOS never unloads a library that has one
export MOONBIT_ALLOCATOR="${ALLOCATOR:-system}"
build() { # <package folder>, in a copy of the module, silent unless it fails
  local log; log="$(moon -C "$OUT/build" build --target native --release "$1" 2>&1)" || { echo "$log" >&2; exit 1; }
}
mkdir -p "$OUT/build"; cp -R moon.mod host plugin "$OUT/build"
R=_build/native/release/build
case $1 in
  host) build host; cp "$OUT/build/$R/host/host.exe" "$OUT/host" ;;
  plugin) # moon only makes a static library: the C linker turns it into a shared one
    cp "$2" "$OUT/build/plugin/evaluate.mbt"; build plugin
    cc -dynamiclib -Wl,-dead_strip -Wl,-exported_symbol,_evaluate -Wl,-exported_symbol,_moonbit_init "$OUT/build/$R/plugin/plugin.a" -o "$3" ;;
  proc) cp "$2" "$OUT/build/plugin/evaluate.mbt"; build plugin/program; cp "$OUT/build/$R/plugin/program/program.exe" "$3" ;;
esac
