#!/bin/bash
# see ../SPEC.md; run through ../run.py, which sets OUT
set -eu; . ../env.sh
# an empty local cache for each build, or the second build of a source would only be a file copy
cache="$(mktemp -d)"; trap 'rm -rf "$cache"' EXIT
# apple_m1: by default Zig builds for the processor of this Mac, which may be newer than the one that runs it
opts=(-O safe -fstrip -mcpu=apple_m1 --cache-dir "$cache")
# -install_name: the default is the full path of the output file, which would put this Mac's folders in the plugin
case $1 in
  host)   zig build-exe "${opts[@]}" -lc host.zig -femit-bin="$OUT/host" ;;
  plugin) zig build-lib "${opts[@]}" -dynamic -install_name @rpath/plugin.dylib "$2" -femit-bin="$3" ;;
  proc)   zig build-exe "${opts[@]}" --dep plugin -Mroot=proc_main.zig -Mplugin="$2" -femit-bin="$3" ;;
esac
