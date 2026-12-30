#!/bin/bash
# see ../SPEC.md; run through ../run.py, which sets OUT
set -eu; . ../env.sh
export GOTOOLCHAIN=local GO111MODULE=off GOFLAGS=-trimpath
case $1 in
  host)   go build -o "$OUT/host" host.go ;;
  # -w: with debug information, the library of Go 1.23.6 is refused by the loader of macOS 27 ("chained fixups, seg_count does not match number of segments")
  # Go refuses two plugins with the same plugin path, which by default is a hash of the source: here, name and source
  # (the compiler and the linker must both be told, or Lookup does not find the symbol)
  plugin) id="$(basename "$3" .so)_$(shasum "$2" | cut -c1-8)"
          go build -buildmode=plugin -gcflags="-p=$id" -ldflags="-w -pluginpath=$id" -o "$3" "$2" ;;
  proc)   d="$OUT/proc/src_$(basename "$2" .go)"; mkdir -p "$d"; cp "$2" proc_main.go "$d" # go wants the files in one folder
          go build -o "$3" "$d"/*.go ;;
esac
