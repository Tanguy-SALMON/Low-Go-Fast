#!/bin/bash
# see ../SPEC.md; run through ../run.py, which sets OUT
set -eu; . ../env.sh
export ELIXIR_ERL_OPTIONS="+fnu" # UTF-8 whatever the locale of the caller
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
case $1 in
  host) mkdir -p "$OUT/ebin"; elixirc -o "$OUT/ebin" host.ex
    printf '#!/bin/bash\nexec elixir --erl +fnu -pa "$(dirname "$0")/ebin" -e "Host.main(System.argv())" -- "$@"\n' >"$OUT/host"; chmod +x "$OUT/host" ;;
  plugin) # the VM knows a module by the name written in it, and holds one module per name: the module is named after the file here
    name="$(basename "$3" .beam)"; module="Plugins.$(printf %s "${name:0:1}" | tr a-z A-Z)${name:1}"
    sed "s/^defmodule Plugin do/defmodule $module do/" "$2" >"$T/$name.ex"
    elixirc -o "$T" "$T/$name.ex"; mv "$T/Elixir.$module.beam" "$3" ;;
  proc) mkdir -p "$3.ebin"; elixirc -o "$3.ebin" "$2" proc_main.ex
    printf '#!/bin/bash\nexec elixir --erl +fnu -pa "$0.ebin" -e "ProcMain.main()"\n' >"$3"; chmod +x "$3" ;;
esac
