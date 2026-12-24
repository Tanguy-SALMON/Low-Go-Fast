;;;; Tests of the exact number formatting: the vectors of SPEC 8.4.

(in-package #:langbench-tests)

(defun fixed (x)
  (langbench::format-fixed-6 x))

(deftest format.tie-to-even (fixed 0.0078125d0) "0.007812")
(deftest format.negative-tie (fixed -0.0078125d0) "-0.007812")
(deftest format.below-half (fixed 2.5d-7) "0.000000")
(deftest format.small-negative (fixed -2.5d-7) "-0.000000")
(deftest format.just-below-half (fixed 5d-7) "0.000000")
(deftest format.half-up (fixed 1.5d-6) "0.000002")
(deftest format.many-digits (fixed 123.4567885d0) "123.456789")
(deftest format.negative-zero (fixed -0d0) "-0.000000")
(deftest format.third (fixed (/ 1d0 3d0)) "0.333333")
(deftest format.zero (fixed 0d0) "0.000000")
(deftest format.large (fixed 1d22) "10000000000000000000000.000000")
(deftest format.denormal (fixed least-positive-double-float) "0.000000")
(deftest format.carry (fixed 0.9999999d0) "1.000000")

(deftest hex.negative-net
    (langbench::hex64 (langbench::double-bits -1d0))
  "bff0000000000000")
(deftest hex.padding (langbench::hex64 #xabc) "0000000000000abc")
