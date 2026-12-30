#!/bin/bash
# see ../SPEC.md; run through ../run.py, which sets OUT. Python has no build step: a plugin is its source file
set -eu; . ../env.sh
case $1 in
  host)   cp host.py "$OUT/host"; chmod +x "$OUT/host" ;;
  plugin) cp "$2" "$3" ;;
  proc)   { echo '#!/usr/bin/env python3'; cat "$2" proc_main.py; } >"$3"; chmod +x "$3" ;;
esac
