#!/bin/bash
# see ../SPEC.md; run through ../run.py, which sets OUT
set -eu; . ../env.sh
V=(v -prod -cc cc)
case $1 in
  host)   "${V[@]}" -o "$OUT/host" host.v ;;
  plugin) "${V[@]}" -shared -o "$3" "$2" ;;
  proc)   T="$(mktemp -d "$OUT/proc.XXXX")"; mkdir "$T/plugin"  # an import is a folder: one per plugin
          cp proc_main.v "$T/"; cp "$2" "$T/plugin/"
          "${V[@]}" -o "$3" "$T/proc_main.v" ;;
esac
