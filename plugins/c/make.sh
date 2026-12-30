#!/bin/bash
# see ../SPEC.md; run through ../run.py, which sets OUT
set -eu; . ../env.sh
case $1 in
  host)   cc -O2 -std=c17 -Wall -Wextra host.c -o "$OUT/host" ;;
  plugin) cc -O2 -std=c17 -Wall -Wextra -dynamiclib "$2" -o "$3" ;;
  proc)   cc -O2 -std=c17 -Wall -Wextra "$2" proc_main.c -o "$3" ;;
esac
