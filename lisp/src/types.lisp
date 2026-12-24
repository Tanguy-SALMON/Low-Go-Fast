;;;; Types shared by every file, and the constructor of price arrays.

(in-package #:langbench)

(deftype index ()
  "A bar index, bar count or indicator period."
  '(integer 0 #.(ash most-positive-fixnum -4)))

(deftype u64 ()
  "An unsigned 64-bit integer: hashes and the bits of a double."
  '(unsigned-byte 64))

(deftype octets ()
  "The raw bytes of a file."
  '(simple-array (unsigned-byte 8) (*)))

(deftype f64-vector ()
  "One double per bar, stored unboxed."
  '(simple-array double-float (*)))

(defun make-f64-vector (count)
  "A zero-filled array of COUNT doubles."
  (make-array count :element-type 'double-float :initial-element 0d0))
