;;;; Tests of the command line and of the thread runner.

(in-package #:langbench-tests)

(defun exit-code (&rest arguments)
  "Exit code of the program on ARGUMENTS, its messages dropped."
  (let ((*error-output* (make-broadcast-stream))
        (*standard-output* (make-broadcast-stream)))
    (langbench::run arguments)))

(deftest arguments.default-step
    (langbench::parse-arguments '("data" "out.txt" "10"))
  "data" "out.txt" 10 1)

(deftest arguments.usage-errors
    (list (exit-code)
          (exit-code "data" "out")
          (exit-code "data" "out" "1" "1" "1")
          (exit-code "data" "out" "0")
          (exit-code "data" "out" "-1")
          (exit-code "data" "out" "two")
          (exit-code "data" "out" "1" "0")
          (exit-code "data" "out" "1" "1.5"))
  (2 2 2 2 2 2 2 2))

(deftest arguments.missing-folder
    (exit-code "/nonexistent-langbench-folder" "/nonexistent-langbench-folder/out" "1")
  1)

(deftest threads.error-reaches-the-caller
    (handler-case (langbench::run-on-threads 3 (lambda () (error "boom")))
      (error (condition) (princ-to-string condition)))
  "boom")

(defun wave-series (name bars period)
  "Synthetic test candles: a triangle wave of PERIOD bars, zigzagging so that the RSI stays
below its ceiling."
  (let ((closes (langbench::make-f64-vector bars)))
    (dotimes (i bars)
      (setf (aref closes i) (+ 100d0
                             (* 0.1d0 (abs (- (mod i period) (floor period 2))))
                             (if (evenp i) 0.3d0 -0.3d0))))
    (langbench::make-series
     :name name
     :opens closes
     :highs (map 'langbench::f64-vector (lambda (x) (+ x 0.05d0)) closes)
     :lows (map 'langbench::f64-vector (lambda (x) (- x 0.05d0)) closes)
     :closes closes)))

(deftest threads.same-results
    (let* ((symbols (vector (wave-series "A" 3000 200) (wave-series "B" 2500 330)))
           (settings (langbench::select-settings (langbench::make-grid) 256))
           (one (langbench::run-units settings symbols 1))
           (four (langbench::run-units settings symbols 4)))
      (values (equalp one four)
              (plusp (reduce #'+ (langbench::results-trades one)))))
  t t)
