;;;; Helpers shared by the tests.

(in-package #:langbench-tests)

(defun octets (text)
  "The bytes of TEXT, a string."
  (coerce (sb-ext:string-to-octets text :external-format :utf-8) 'langbench::octets))

(defun lines (&rest lines)
  "The bytes of a file made of LINES, each ended by a newline."
  (octets (format nil "~{~A~%~}" lines)))

(defun doubles (&rest numbers)
  "An array of doubles."
  (coerce (mapcar (lambda (number) (float number 1d0)) numbers) 'langbench::f64-vector))

(defun scratch-vector (count)
  "An indicator array filled with a marker, to see which entries are written."
  (fill (langbench::make-f64-vector count) -1d0))

(defun close-to-p (expected actual)
  "True when two sequences of doubles agree to 1e-9."
  (every (lambda (a b) (< (abs (- a b)) 1d-9)) expected actual))
