;;;; Command line (SPEC 1), standard output and timing (SPEC 8.2 and 9).

(in-package #:langbench)

(defvar *build-label* "dev"
  "The build label printed on line 1; build.lisp sets it before it saves the executable.")

(define-condition usage-error (error)
  ((reason :initarg :reason :reader usage-error-reason))
  (:documentation "The command line is invalid.")
  (:report (lambda (condition stream)
             (format stream "~A~%usage: langbench <data_dir> <out_file> <threads> [step]"
                     (usage-error-reason condition)))))

(defun parse-count (label text)
  "TEXT as an integer >= 1. Signal USAGE-ERROR, naming the argument LABEL, otherwise."
  (let ((value (and (plusp (length text))
                    (every (lambda (character) (char<= #\0 character #\9)) text)
                    (parse-integer text))))
    (if (and value (plusp value))
        value
        (error 'usage-error
               :reason (format nil "~A must be an integer >= 1, not ~S" label text)))))

(defun parse-arguments (arguments)
  "The data folder, results file, threads and step in ARGUMENTS, a list of strings."
  (unless (<= 3 (length arguments) 4)
    (error 'usage-error
           :reason (format nil "expected 3 or 4 arguments, got ~D" (length arguments))))
  (destructuring-bind (folder output threads &optional (step "1")) arguments
    (values folder output (parse-count "threads" threads) (parse-count "step" step))))

(defun monotonic-seconds ()
  "Seconds on the monotonic clock of the system, as an exact rational."
  (multiple-value-bind (seconds nanoseconds)
      (sb-unix:clock-gettime sb-unix:clock-monotonic)
    (+ seconds (/ nanoseconds 1000000000))))

(defmacro timed (form)
  "The value of FORM, and the seconds it took."
  (let ((start (gensym "START")))
    `(let ((,start (monotonic-seconds)))
       (values ,form (- (monotonic-seconds) ,start)))))

(defun run-backtest (folder output threads step)
  "Load FOLDER, run the grid, write the file OUTPUT and print the 4 lines of the report."
  (let* ((grid (make-grid))
         (settings (select-settings grid step)))
    (multiple-value-bind (symbols load-time) (timed (load-candles folder))
      (multiple-value-bind (results compute-time) (timed (run-units settings symbols threads))
        (multiple-value-bind (ignored write-time)
            (timed (write-results output settings symbols results))
          (declare (ignore ignored))
          (format t "lang=lisp build=~A threads=~D~%" *build-label* threads)
          (format t "symbols=~D bars=~D settings=~D units=~D~%"
                  (length symbols)
                  (reduce #'+ symbols :key #'series-count)
                  (length grid)
                  (* (length settings) (length symbols)))
          (format t "~A~%" (summary-line results))
          (format t "load_s=~,3F compute_s=~,3F write_s=~,3F~%"
                  load-time compute-time write-time))))))

(defun run (arguments)
  "Run the program on ARGUMENTS, a list of strings, and return its exit code."
  (flet ((fail (condition code)
           (format *error-output* "langbench: ~A~%" condition)
           code))
    (handler-case (progn
                    (multiple-value-call #'run-backtest (parse-arguments arguments))
                    (finish-output)
                    0)
      (usage-error (condition) (fail condition 2))
      (error (condition) (fail condition 1))
      (sb-sys:interactive-interrupt () (fail "interrupted" 130)))))

(defun main ()
  "Entry point of the executable."
  (sb-ext:disable-debugger)
  (sb-ext:exit :code (run (rest sb-ext:*posix-argv*))))
