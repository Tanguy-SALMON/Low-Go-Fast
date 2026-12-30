(in-package :plugin)
(defun evaluate (closes)
  (declare (type (simple-array double-float (*)) closes))
  (- (aref closes (1- (length closes))) (aref closes 0)))
