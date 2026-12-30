#!/bin/bash
# see ../SPEC.md; run through ../run.py, which sets OUT. Nothing is compiled: node strips the types when it loads a file
set -eu; . ../env.sh
script() { printf '#!/bin/bash\n%s\n' "$2" >"$1"; chmod +x "$1"; }
case $1 in
  # --expose-gc: a checkpoint measures what is still referenced, not what the collector has not looked at yet
  host)   cp host.mts "$OUT/host.mts"; script "$OUT/host" 'exec node --expose-gc "$(dirname "$0")/host.mts" "$@"' ;;
  plugin) cp "$2" "$3" ;;
  proc)   cp "$2" "$3.plugin.mts"; cp proc_main.mts "$3.mts"; script "$3" 'exec node "$0.mts" "$0.plugin.mts"' ;;
esac
