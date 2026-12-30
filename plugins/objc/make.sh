#!/bin/bash
# see ../SPEC.md; run through ../run.py, which sets OUT
set -eu; . ../env.sh
O=(cc -O2 -fobjc-arc -Wall -Wextra -I. -framework Foundation)
class() { echo "-DPluginClass=Plugin_$(basename "${1%.*}")"; }
case $1 in
  host)   "${O[@]}" -DPluginClass=HostFirst host.m -o "$OUT/host" ;;
  plugin) "${O[@]}" -bundle "$(class "$3")" "$2" -o "$3" ;; # -bundle, not -dynamiclib: dyld never unloads a dylib that holds a class
  proc)   "${O[@]}" "$(class "$3")" "$2" proc_main.m -o "$3" ;;
esac
