;;;; Tests of the candle parser.

(in-package #:langbench-tests)

(defun price (text)
  (langbench::parse-price (octets text) 0 (length text)))

(defun price-bits (text)
  (langbench::double-bits (price text)))

(defun timestamp (text)
  (langbench::parse-timestamp (octets text) 0 (length text)))

(defun parse (&rest lines)
  (langbench::parse-candles "TEST" (apply #'lines lines)))

(defun parse-failure (&rest lines)
  "The line number and reason of the DATA-ERROR signalled for LINES."
  (handler-case (progn (apply #'parse lines) :no-error)
    (langbench::data-error (condition)
      (values (langbench::data-error-line condition)
              (langbench::data-error-reason condition)))))

(deftest price.decimal (price "78151.78") 78151.78d0)
(deftest price.integer (price "42") 42d0)
(deftest price.negative (price "-0.5") -0.5d0)
(deftest price.negative-zero (= (price-bits "-0.0") (ash 1 63)) t)
(deftest price.small (price "0.000000000000001") 1d-15)
(deftest price.15-digits (price "1234567890.12345") 1234567890.12345d0)
(deftest price.leading-zeros (price "000.07464") 0.07464d0)
(deftest price.malformed
    (mapcar #'price '("" "-" "." "1." ".5" "1.2.3" "1e5" "+1" " 1" "--1" "1234567890123456"))
  (nil nil nil nil nil nil nil nil nil nil nil))

(deftest timestamp.valid (mapcar #'timestamp '("0" "1793796180" "-60")) (0 1793796180 -60))
(deftest timestamp.malformed
    (mapcar #'timestamp '("" "-" "1.0" "12a" "+1" "1234567890123456789"))
  (nil nil nil nil nil nil))

(deftest candles.columns
    (let ((series (parse "60,1.5,2.5,0.5,2,9" "120,2,3,1,2.25,7.5")))
      (list (langbench::series-name series)
            (langbench::series-count series)
            (langbench::series-opens series)
            (langbench::series-highs series)
            (langbench::series-lows series)
            (langbench::series-closes series)))
  ("TEST" 2 #(1.5d0 2d0) #(2.5d0 3d0) #(0.5d0 1d0) #(2d0 2.25d0)))

(deftest candles.carriage-return-and-empty-lines
    (langbench::series-closes
     (parse (format nil "60,1,1,1,1,5~C" #\Return) "" (string #\Return) "120,2,2,2,2,5"))
  #(1d0 2d0))

(deftest candles.last-line-without-newline
    (langbench::series-count (langbench::parse-candles "TEST" (octets "60,1,1,1,1,5")))
  1)

(deftest candles.empty-file (langbench::series-count (parse)) 0)

(deftest candles.five-fields (parse-failure "60,1,1,1,1")
  1 "expected 6 comma-separated fields")
(deftest candles.seven-fields (parse-failure "60,1,1,1,1,5,6")
  1 "expected 6 comma-separated fields")
(deftest candles.bad-price (parse-failure "60,1,1,1,1,5" "120,1,x,1,1,5")
  2 "bad high price")
(deftest candles.bad-timestamp (parse-failure "6o,1,1,1,1,5")
  1 "bad timestamp")
(deftest candles.missing-volume (parse-failure "60,1,1,1,1,")
  1 "missing volume")
(deftest candles.repeated-timestamp (parse-failure "60,1,1,1,1,5" "60,1,1,1,1,5")
  2 "timestamp 60 does not follow 60")
