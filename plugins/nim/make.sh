#!/bin/bash
# see ../SPEC.md; run through ../run.py, which sets OUT
set -eu; . ../env.sh
nim_c() { nim c -f --hints:off --warnings:off -d:release "$@"; } # -f: always a full build; -d:release keeps the bound checks, -d:danger would not
# host and plugins share one runtime library, libnimrtl.dylib, as the compiler guide asks: https://nim-lang.org/docs/nimc.html#dll-generation
case $1 in
  host)   nim_c --nimcache:"$OUT/nimcache/rtl" -o:"$OUT/libnimrtl.dylib" "$(dirname "$(which nim)")/../lib/nimrtl.nim"
          nim_c -d:useNimRtl --passL:-rpath --passL:@executable_path --nimcache:"$OUT/nimcache/host" -o:"$OUT/host" host.nim ;;
  plugin) nim_c -d:useNimRtl --app:lib --passL:-dead_strip --nimcache:"$OUT/nimcache/plugin" -o:"$3" "$2" ;;
  proc)   nim_c --import:"$2" --nimcache:"$OUT/nimcache/proc" -o:"$3" proc_main.nim ;;
esac
