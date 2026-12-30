;;; stand-alone form of a plugin: one line of closes in, one value out
(defun main ()
  (sb-ext:disable-debugger) ; an error ends the program with status 1 instead of opening the debugger
  (setf *read-default-float-format* 'double-float *read-eval* nil)
  (loop for line = (read-line *standard-input* nil)
        while line
        do (let ((closes (with-input-from-string (in line)
                           (loop for x = (read in nil) while x collect (coerce x 'double-float)))))
             (format t "~f~%" (plugin::evaluate (coerce closes '(simple-array double-float (*)))))
             (finish-output))))
