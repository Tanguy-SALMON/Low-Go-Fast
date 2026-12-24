;;;; Exact text of a double: 6 decimals (SPEC 8.4) and its 64 bits (SPEC 8.1).

(in-package #:langbench)

(defun double-bits (x)
  "The IEEE-754 bits of the double X as an unsigned integer."
  (ldb (byte 64 0) (sb-kernel:double-float-bits x)))

(defun hex64 (bits)
  "BITS as 16 lowercase hexadecimal digits."
  (format nil "~(~16,'0X~)" bits))

(defun format-fixed-6 (x)
  "The double X with 6 decimals, its exact binary value correctly rounded, ties to even.
The minus sign follows the sign bit, so a tiny negative number prints as -0.000000."
  ;; RATIONAL is exact, and ROUND on a ratio rounds to nearest with ties to even.
  (let ((millionths (round (* (abs (rational x)) 1000000))))
    (multiple-value-bind (units fraction) (floor millionths 1000000)
      (format nil "~:[~;-~]~D.~6,'0D" (minusp (float-sign x)) units fraction))))
