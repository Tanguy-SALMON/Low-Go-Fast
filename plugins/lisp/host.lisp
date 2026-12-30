;;; Plugin host in Common Lisp: LOAD of a compiled file (.fasl), one package per plugin. Contract and modes: ../SPEC.md
(setf *read-default-float-format* 'double-float)
(deftype closes () '(simple-array double-float (*)))
(defun fresh-closes () (coerce '(100.0 102.0 101.0 105.0 107.0 106.0 110.0 109.0) 'closes))
(sb-ext:defglobal *closes* (fresh-closes))

(defun say (control &rest args)
  (format t "~?~%" control args)
  (finish-output))

(defun reason (x) ; on one line
  (substitute #\Space #\Newline (format nil "~a: ~a" (type-of x) x)))

;;; A compiled file names its symbols by package, and every plugin says PLUGIN. Each load gets a new package of that name,
;;; deleted once the function is in hand: helpers of two plugins never meet, and nothing but the function keeps the code alive.
(defun load-plugin (path)
  (let ((package (or (find-package :plugin) (make-package :plugin :use '(:cl)))))
    (unwind-protect
         (progn
           (load path)
           (let ((name (find-symbol "EVALUATE" package)))
             (unless (and name (fboundp name)) (error "no function evaluate"))
             (fdefinition name)))
      (delete-package package))))

(defun value (fn closes) (coerce (funcall (the function fn) closes) 'double-float))

(defun name (path) ; file name without .fasl; "native", or a * in it would come back as \\*
  (let ((file (file-namestring (sb-ext:native-namestring path)))) (subseq file 0 (- (length file) 5))))

(defun listing (folder)
  (sort (loop for path in (directory (merge-pathnames "*.fasl" (sb-ext:parse-native-namestring folder nil *default-pathname-defaults* :as-directory t))
                                     :resolve-symlinks nil)
              unless (char= #\. (char (sb-ext:native-namestring (file-namestring path)) 0)) collect path)
        #'string< :key #'name))

(defun stamp (path)
  "(inode seconds nanoseconds size), or NIL when the file is gone; SB-POSIX:STAT stops at the second."
  (sb-alien:with-alien ((st (array (sb-alien:unsigned 64) 18))) ; struct stat of macOS, 144 bytes
    (when (zerop (sb-alien:alien-funcall (sb-alien:extern-alien "stat" (function sb-alien:int sb-alien:c-string (* t)))
                                         (sb-ext:native-namestring path) (sb-alien:addr st)))
      (mapcar (lambda (i) (sb-alien:deref st i)) '(1 6 7 12)))))

;;; SERIOUS-CONDITION and not ERROR: running out of stack or heap is not an ERROR.
(defun watch (folder)
  (let ((known (make-hash-table :test 'equal)) last (first t)) ; name -> (stamp . function or NIL)
    (loop
      (let ((seen '()))
        (dolist (path (listing folder))
          (let* ((name (name path)) (stamp (stamp path)))
            (when stamp
              (push name seen)
              (unless (equal stamp (car (gethash name known)))
                (let ((entry (setf (gethash name known) (list stamp))))
                  (handler-case (progn (setf (cdr entry) (load-plugin path)) (say "load ~a" name))
                    (serious-condition (x) (say "loadfail ~a ~a" name (reason x)))))))))
        (dolist (name (loop for name being the hash-keys of known collect name))
          (unless (member name seen :test #'string=)
            (remhash name known)
            (say "unload ~a" name))))
      (let ((line (with-output-to-string (out)
                    (write-string "tick" out)
                    (dolist (name (sort (loop for name being the hash-keys of known collect name) #'string<))
                      (let ((entry (gethash name known)))
                        (when (cdr entry)
                          (handler-case (format out " ~a=~f" name (value (cdr entry) (fresh-closes)))
                            (serious-condition (x)
                              (setf (cdr entry) nil)
                              (say "error ~a ~a" name (reason x))))))))))
        (unless (equal line last) (say "~a" (setf last line))))
      (when first (say "ready") (setf first nil))
      (sleep .05))))

(defun mark (label) ; the collector runs first: memory is read after it, as with any language that has one
  (sb-ext:gc :full t)
  (say "mark ~a" label)
  (unless (read-line *standard-input* nil) (sb-ext:exit :code 1)))

(defun once (path) (value (load-plugin path) *closes*))

(defun cycles (folder)
  (let ((fleet (listing folder)) (sum 0.0))
    (dotimes (i 10) (incf sum (once (first fleet))))
    (mark "warm")
    (dolist (path fleet) (incf sum (once path)))
    (mark "c100")
    (dotimes (i 9) (dolist (path fleet) (incf sum (once path))))
    (mark "c1000")
    (say "sum ~f" sum)))

(sb-ext:defglobal *kept* '())
(defun many (folder)
  (mark "empty")
  (setf *kept* (mapcar #'load-plugin (listing folder)))
  (let ((sum (reduce #'+ *kept* :key (lambda (fn) (value fn *closes*)))))
    (mark "loaded")
    (say "sum ~f" sum)))

(declaim (notinline first-static))
(defun first-static (closes)
  (declare (type closes closes))
  (aref closes 0))

(defun now () ; nanoseconds
  (multiple-value-bind (s ns) (sb-unix:clock-gettime sb-unix:clock-monotonic) (+ (* s 1000000000) ns)))

(sb-ext:defglobal *sink* 0.0)
(defmacro per-call (call) ; best of 5 loops of at least 100 ms; CALL uses the variable CLOSES
  `(let ((best sb-ext:double-float-positive-infinity) (closes (fresh-closes)) (x 0.0) (sum 0.0))
     (declare (type double-float best x sum) (type closes closes) (optimize speed))
     (dotimes (rep 5)
       (let ((start (now)) (spent 0) (n 0))
         (declare (type (unsigned-byte 62) start spent n))
         (loop while (< spent 100000000)
               do (dotimes (i 100000)
                    (incf x)
                    (setf (aref closes 0) x)
                    (incf sum (the double-float ,call)))
                  (incf n 100000)
                  (setf spent (- (the (unsigned-byte 62) (now)) start)))
         (setf best (min best (/ (float spent 1.0) (float n 1.0))))))
     (setf *sink* sum)
     best))
(defun static-ns () (per-call (first-static closes)))
(defun call-ns (fn) (declare (type function fn)) (per-call (funcall fn closes)))

(defun median (times) (nth (floor (length times) 2) (sort times #'<)))

(defun bench (folder first)
  (say "load_us ~,3f" (/ (median (loop for path in (listing folder) collect (let ((t0 (now))) (once path) (- (now) t0)))) 1000))
  (say "static_ns ~,3f" (static-ns))
  (say "call_ns ~,3f" (call-ns (load-plugin (sb-ext:parse-native-namestring first)))))

;; :error defaults to :output, which would mix the backtrace of a dying child with its answers
(defun start (program) (sb-ext:run-program program '() :input :stream :output :stream :error nil :wait nil))

(defun ask (child) ; the answer, or NIL when the child is gone
  (handler-case
      (progn
        (format (sb-ext:process-input child) "~{~f~^ ~}~%" (coerce *closes* 'list))
        (finish-output (sb-ext:process-input child))
        (let ((line (read-line (sb-ext:process-output child) nil)))
          (and line (let ((*read-eval* nil)) (read-from-string line)))))
    (stream-error () nil)))

(defun proc (good bad)
  (let ((child (start good)) (faulty nil))
    (say "value ~f" (ask child))
    (say "proc_us ~,3f" (/ (median (loop repeat 2000 collect (let ((t0 (now))) (ask child) (- (now) t0)))) 1000))
    (setf faulty (start bad))
    (unless (ask faulty)
      (sb-ext:process-wait faulty)
      (say "survived child ~(~a~) with ~a" (sb-ext:process-status faulty) (sb-ext:process-exit-code faulty)))
    (say "value ~f" (ask child))
    (close (sb-ext:process-input child))
    (sb-ext:process-wait child)))

(defun main ()
  (sb-ext:disable-debugger)
  (destructuring-bind (mode &rest args) (rest sb-ext:*posix-argv*)
    (apply (cdr (assoc mode '(("watch" . watch) ("cycles" . cycles) ("many" . many) ("bench" . bench) ("proc" . proc)) :test #'string=)) args)))
