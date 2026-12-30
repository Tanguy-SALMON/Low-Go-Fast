#!/bin/bash
# see ../SPEC.md; run through ../run.py, which sets OUT
set -eu; . ../env.sh
case $1 in
  host) sweat build host.swt --release -o "$OUT/host" --human ;;
  plugin) # on macOS, Sweat 1.2.4 only writes executables; its iOS target writes a real object file, linked for iOS, then marked as macOS
    T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
    sweat build "$2" --release --target ios-arm64 --emit-obj -o "$T/p.o" --human
    xcrun --sdk iphoneos clang -target arm64-apple-ios15.0 -dynamiclib -install_name @rpath/plugin.dylib -Wl,-headerpad,0x100 "$T/p.o" -o "$T/ios.dylib"
    vtool -set-build-version macos 11.0 11.0 -replace -output "$T/mac.dylib" "$T/ios.dylib"
    codesign -f -s - "$T/mac.dylib" 2>/dev/null; mv "$T/mac.dylib" "$3" ;;
  proc) T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
    { grep -h '^use ' "$2" proc_main.swt; grep -hv '^use ' "$2" proc_main.swt; } >"$T/proc.swt" # one module: imports come first
    sweat build "$T/proc.swt" --release -o "$3" --human ;;
esac
