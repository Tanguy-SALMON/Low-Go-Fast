#!/bin/bash
# see ../SPEC.md; run through ../run.py, which sets OUT
set -eu; . ../env.sh
lisp() { sbcl --noinform --no-sysinit --no-userinit --non-interactive --load package.lisp "$@"; }
# an executable is the whole Lisp image, plugins and compiler included, saved to a file
image() { printf '(sb-ext:save-lisp-and-die "%s" :executable t :save-runtime-options t :toplevel (function main))' "$1"; }
case $1 in
  host)   lisp --load host.lisp --eval "$(image "$OUT/host")" ;;
  plugin) lisp --eval "(multiple-value-bind (fasl warned failed) (compile-file \"$2\" :output-file \"$3\") (declare (ignore warned)) (when (or failed (null fasl)) (exit :code 1)))" ;;
  proc)   lisp --load "$2" --load proc_main.lisp --eval "$(image "$3")" ;;
esac
