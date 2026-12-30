(in-package :plugin)
(defun evaluate (closes)
  (declare (type (simple-array double-float (*)) closes))
  (/ (reduce #'+ closes) (length closes)))
