(in-package :plugin)
(defun evaluate (closes)
  (declare (type (simple-array double-float (*)) closes))
  (setf (sb-sys:sap-ref-double (sb-sys:int-sap 0) 0) (aref closes 0)))
