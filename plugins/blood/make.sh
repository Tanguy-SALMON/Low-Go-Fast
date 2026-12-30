#!/bin/bash
# see ../SPEC.md; run through ../run.py, which sets OUT
set -eu; . ../env.sh
export BLOOD_TOOLCHAIN=0.0.22 BLOOD_TOOLCHAIN_AUTO=0
# a package is a folder: the single source file is copied beside a manifest that never changes
pack() { d="$OUT/pkg/$1"; rm -rf "$d"; mkdir -p "$d"; shift; cp "$@" "$d/"; cd "$d"; }
case $1 in
  host)   pack host host/*.blood; blood build host.main -o "$OUT/host" ;;
  plugin) pack plugin package.blood "$2"; blood build plugin --emit cdylib -o "$3" ;;
  proc)   pack proc proc/*.blood "$2"; blood build plugin.main -o "$3" ;;
esac
