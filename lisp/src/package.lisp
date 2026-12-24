;;;; The single package of the backtest.

(defpackage #:langbench
  (:use #:common-lisp)
  (:documentation "Strategy backtest over minute candles; the rules are in ../SPEC.md.")
  (:export #:main))
