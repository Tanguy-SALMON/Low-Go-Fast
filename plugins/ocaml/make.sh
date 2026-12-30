#!/bin/bash
# see ../SPEC.md; run through ../run.py, which sets OUT
set -eu; . ../env.sh
O="$OUT/obj"; SDK="$OUT/sdk"; mkdir -p "$O" "$SDK"
case $1 in
  host)
    cp contract.ml contract.mli host.ml "$O"; cd "$O"
    ocamlopt -opaque -c contract.mli contract.ml
    cp contract.cmi "$SDK" # all a plugin's author needs; -opaque and no contract.cmx: plugins do not depend on how it is implemented
    # -linkall: a plugin can only use the standard modules that are inside the host
    ocamlopt -linkall -I +unix -I +dynlink unix.cmxa dynlink.cmxa contract.cmx host.ml -o "$OUT/host" ;;
  plugin|proc) # each build has its own folder: ocamlopt writes its intermediate files beside the source
    T="$(mktemp -d "$O/build.XXXXXX")"; cp "$2" "$T/plugin.ml"
    if [ "$1" = plugin ]; then ocamlopt -shared -I "$SDK" "$T/plugin.ml" -o "$3"
    else cp proc_main.ml "$T"; ocamlopt -I "$O" "$O/contract.cmx" "$T/plugin.ml" "$T/proc_main.ml" -o "$3"; fi
    rm -r "$T" ;;
esac
