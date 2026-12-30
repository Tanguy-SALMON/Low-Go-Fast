#!/bin/bash
# see ../SPEC.md; run through ../run.py, which sets OUT
set -eu; . ../env.sh
case $1 in
  host)   odin build host.odin -file -o:speed -vet -out:"$OUT/host" ;;
  plugin) odin build "$2" -file -build-mode:dll -o:speed -vet -out:"$3" ;;
  proc)   # one directory is one package: the plugin and its main together
    d="$OUT/procsrc/$(basename "$3")"; mkdir -p "$d"; cp "$2" proc_main.odin "$d/"
    odin build "$d" -o:speed -vet -out:"$3" ;;
esac
