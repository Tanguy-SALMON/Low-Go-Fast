#!/bin/bash
# see ../SPEC.md; run through ../run.py, which sets OUT
set -eu; . ../env.sh
R=(rustc --edition 2024 -O --remap-path-prefix "$PWD/=")
case $1 in
  host)   "${R[@]}" host.rs -o "$OUT/host" ;;
  plugin) "${R[@]}" --crate-type cdylib --crate-name plugin "$2" -o "$3" ;;
  proc)   T="$(mktemp -d "$OUT/proc.XXXX")"
          "${R[@]}" --crate-type rlib --crate-name plugin "$2" -o "$T/libplugin.rlib"
          "${R[@]}" proc_main.rs --extern plugin="$T/libplugin.rlib" -o "$3" ;;
esac
