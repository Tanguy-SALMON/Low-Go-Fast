#!/bin/bash
# SBCL as a shared library, needed by a C program that calls Lisp. The installed SBCL does not ship it, so it is built from the
# sources of the same version, once, into bin/ (kept out of git). Takes several minutes. Called by cousins.sh when bin/ is missing.
set -eu; cd "$(dirname "$0")"; . ../env.sh
V="$(sbcl --version | cut -d' ' -f2)"; W="$PWD/../out/lisp/libsbcl"; mkdir -p "$W" bin
curl -fsSL "https://github.com/sbcl/sbcl/archive/refs/tags/sbcl-$V.tar.gz" | tar xz -C "$W"
( cd "$W/sbcl-sbcl-$V"; echo "\"$V\"" >version.lisp-expr
  sh make.sh --xc-host='sbcl --no-sysinit --no-userinit' && sh make-shared-library.sh ) >"$W/log.txt" 2>&1
cp "$W/sbcl-sbcl-$V"/{src/runtime/sbcl,output/sbcl.core,src/runtime/libsbcl.so} bin/
