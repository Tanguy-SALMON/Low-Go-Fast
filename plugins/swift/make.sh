#!/bin/bash
# see ../SPEC.md; run through ../run.py, which sets OUT
set -eu; . ../env.sh
case $1 in
  host)   swiftc -O -swift-version 6 host.swift -o "$OUT/host" ;;
  plugin) swiftc -O -swift-version 6 -parse-as-library -emit-library "$2" -o "$3" ;;
  proc)   swiftc -O -swift-version 6 -parse-as-library -module-name Program "$2" proc_main.swift -o "$3" ;;
esac
