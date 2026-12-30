#!/bin/bash
# see ../SPEC.md; run through ../run.py, which sets OUT. Kujo has no compile step: a plugin is its source file
set -eu; . ../env.sh
case $1 in
  host) mkdir -p "$OUT/plugcopy"; cp host.kujo "$OUT/host.kujo"
        printf '#!/bin/bash\nD="$(cd "$(dirname "$0")" && pwd)"; export KUJO_MODULE_PATH="$D/plugcopy" SLOT="$D/plugcopy/slot.kujo"\nexec kujo run --scheduler-no-timeout "$D/host.kujo" -- "$@"\n' >"$OUT/host"; chmod +x "$OUT/host" ;;
  plugin) kujo check "$2" >/dev/null; cp "$2" "$3" ;;
  proc) mkdir -p "$3.src"; cp "$2" "$3.src/plugin.kujo"; cp proc_main.kujo "$3.src/main.kujo"
        printf '#!/bin/bash\nexec kujo run --scheduler-no-timeout "$0.src/main.kujo" -- "$@"\n' >"$3"; chmod +x "$3" ;;
esac
