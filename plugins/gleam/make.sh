#!/bin/bash
# see ../SPEC.md; run through ../run.py, which sets OUT
set -eu; . ../env.sh
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
package() { mkdir -p "$T/src"; printf 'name = "%s"\nversion = "1.0.0"\n' "$1" >"$T/gleam.toml"; } # no dependency: builds offline
case $1 in
  host) package host; cp host.gleam host_static.gleam host_ffi.erl "$T/src/"
    (cd "$T" && gleam build --warnings-as-errors && gleam export escript); mv "$T/host" "$OUT/host" ;;
  plugin) # Gleam names a module after its path: src/plugin/alpha.gleam is plugin@alpha for the VM, which holds one module per name
    name="$(basename "$3" .beam)"; package plugin; mkdir "$T/src/plugin"; cp "$2" "$T/src/plugin/$name.gleam"
    (cd "$T" && gleam build --warnings-as-errors); mv "$T/build/dev/erlang/plugin/ebin/plugin@$name.beam" "$3" ;;
  proc) package proc_main; cp "$2" "$T/src/plugin.gleam"; cp proc_main.gleam "$T/src/"
    (cd "$T" && gleam build --warnings-as-errors && gleam export escript); mv "$T/proc_main" "$3" ;;
esac
