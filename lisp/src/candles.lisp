;;;; Loading the candle files (SPEC 3): strict parsing, no repair of bad data.

(in-package #:langbench)

(defconstant +newline+ 10 "Byte that ends a line.")
(defconstant +return+ 13 "Byte dropped when it precedes the newline.")
(defconstant +comma+ 44 "Byte between two fields.")
(defconstant +minus+ 45 "Byte of the sign.")
(defconstant +dot+ 46 "Byte of the decimal point.")

(defconstant +max-digits+ 15 "Most significant digits of a price: its integer is exact.")
(defconstant +max-timestamp-digits+ 18 "Most digits of a timestamp: it stays a fixnum.")

(declaim (type f64-vector *powers-of-ten*))
(sb-ext:defglobal *powers-of-ten*
    (let ((powers (make-f64-vector (1+ +max-digits+))))
      (dotimes (k (1+ +max-digits+) powers)
        (setf (aref powers k) (float (expt 10 k) 1d0))))
  "Exact doubles 1.0, 10.0, ..., 1e15.")

(define-condition data-error (error)
  ((source :initarg :source :reader data-error-source)
   (line :initarg :line :initform nil :reader data-error-line)
   (reason :initarg :reason :reader data-error-reason))
  (:documentation "The candle data breaks a rule of SPEC 3.")
  (:report (lambda (condition stream)
             (format stream "~A~@[, line ~D~]: ~A"
                     (data-error-source condition)
                     (data-error-line condition)
                     (data-error-reason condition)))))

(defstruct series
  "The candles of one symbol; element I of each array is bar I."
  (name "" :type string :read-only t)
  (opens (make-f64-vector 0) :type f64-vector :read-only t)
  (highs (make-f64-vector 0) :type f64-vector :read-only t)
  (lows (make-f64-vector 0) :type f64-vector :read-only t)
  (closes (make-f64-vector 0) :type f64-vector :read-only t))

(defun series-count (series)
  "Number of bars of SERIES."
  (length (series-closes series)))

;;; Fields. A field is the byte range [START, END) of a buffer; the parsers return NIL when
;;; it is malformed, and the caller, who knows the line, signals the error.

(declaim (inline octet-digit))
(defun octet-digit (octet)
  "The value of the decimal digit OCTET, or NIL when it is another byte."
  (declare (type (unsigned-byte 8) octet))
  (when (<= 48 octet 57)
    (- octet 48)))

(defun parse-timestamp (buffer start end)
  "The signed integer in the field, or NIL."
  (declare (type octets buffer) (type index start end))
  (let* ((negative (and (< start end) (= (aref buffer start) +minus+)))
         (first-digit (if negative (1+ start) start))
         (value 0))
    (declare (type (unsigned-byte 60) value))
    (when (<= 1 (- end first-digit) +max-timestamp-digits+)
      (loop for i of-type index from first-digit below end
            for digit = (octet-digit (aref buffer i))
            do (if digit
                   (setf value (+ (* value 10) digit))
                   (return-from parse-timestamp nil)))
      (if negative (- value) value))))

(defun parse-price (buffer start end)
  "The double nearest to the decimal [-]digits[.digits] in the field, or NIL.
Both the digits read as an integer and the power of ten are exact doubles, so the single
division is correctly rounded."
  (declare (type octets buffer) (type index start end))
  (let* ((negative (and (< start end) (= (aref buffer start) +minus+)))
         (first-digit (if negative (1+ start) start))
         (mantissa 0)
         (significant 0)
         (dot nil))
    (declare (type (unsigned-byte 56) mantissa)
             (type index significant)
             (type (or null index) dot))
    (loop for i of-type index from first-digit below end
          for octet = (aref buffer i)
          for digit = (octet-digit octet)
          do (cond (digit
                    (unless (and (zerop mantissa) (zerop digit))
                      (when (> (incf significant) +max-digits+)
                        (return-from parse-price nil)))
                    (setf mantissa (+ (* mantissa 10) digit)))
                   ((and (= octet +dot+) (null dot) (> i first-digit))
                    (setf dot i))
                   (t (return-from parse-price nil))))
    (let ((decimals (if dot (- end dot 1) 0)))
      (declare (type index decimals))
      (when (and (< first-digit end)
                 (if dot (<= 1 decimals +max-digits+) t))
        (let* ((integer (float mantissa 1d0))
               (value (if (zerop decimals)
                          integer
                          (/ integer (aref *powers-of-ten* decimals)))))
          (if negative (- value) value))))))

;;; Lines and files.

(defun split-line (buffer start end commas)
  "Store the positions of the commas of the line [START, END) in COMMAS.
Return true when there are exactly as many commas as COMMAS has elements."
  (declare (type octets buffer) (type index start end) (type simple-vector commas))
  (let ((found 0))
    (declare (type index found))
    (loop for i of-type index from start below end
          do (when (= (aref buffer i) +comma+)
               (when (= found (length commas))
                 (return-from split-line nil))
               (setf (svref commas found) i)
               (incf found)))
    (= found (length commas))))

(defun parse-candles (name buffer)
  "The SERIES called NAME from BUFFER, the bytes of its file. Signal DATA-ERROR if invalid."
  (declare (type octets buffer))
  (let* ((size (length buffer))
         (capacity (1+ (count +newline+ buffer)))
         (columns (loop repeat 4 collect (make-f64-vector capacity)))
         (commas (make-array 5 :initial-element 0))
         (previous nil)
         (bars 0)
         (line 0)
         (start 0))
    (declare (type index size bars line start))
    (flet ((fail (control &rest arguments)
             (error 'data-error :source name
                                :line line
                                :reason (apply #'format nil control arguments))))
      (loop while (< start size)
            do (incf line)
               (let* ((newline (or (position +newline+ buffer :start start) size))
                      (end (if (and (> newline start)
                                    (= (aref buffer (1- newline)) +return+))
                               (1- newline)
                               newline)))
                 (declare (type index newline end))
                 (when (< start end)
                   (unless (split-line buffer start end commas)
                     (fail "expected 6 comma-separated fields"))
                   (let ((timestamp (parse-timestamp buffer start (svref commas 0))))
                     (unless timestamp
                       (fail "bad timestamp"))
                     (when (and previous (<= timestamp previous))
                       (fail "timestamp ~D does not follow ~D" timestamp previous))
                     (setf previous timestamp))
                   (loop for column of-type f64-vector in columns
                         for label in '("open" "high" "low" "close")
                         for field from 0
                         for price = (parse-price buffer
                                                  (1+ (svref commas field))
                                                  (svref commas (1+ field)))
                         do (setf (aref column bars) (or price (fail "bad ~A price" label))))
                   (when (= (1+ (svref commas 4)) end)
                     (fail "missing volume"))
                   (incf bars))
                 (setf start (1+ newline)))))
    (destructuring-bind (opens highs lows closes)
        (loop for column in columns collect (subseq column 0 bars))
      (make-series :name name :opens opens :highs highs :lows lows :closes closes))))

(defun read-octets (path)
  "All the bytes of the file PATH."
  (with-open-file (stream path :element-type '(unsigned-byte 8))
    (let* ((buffer (make-array (file-length stream) :element-type '(unsigned-byte 8)))
           (end (read-sequence buffer stream)))
      (if (= end (length buffer))
          buffer
          (error 'data-error :source (sb-ext:native-namestring path)
                             :reason "the file is shorter than its announced size")))))

(defun candle-files (folder)
  "The .csv files of FOLDER, a native path string, sorted by name in byte order."
  (let ((directory (sb-ext:parse-native-namestring folder nil *default-pathname-defaults*
                                                   :as-directory t)))
    ;; Code point order, which is the order of the UTF-8 bytes. A sub-folder has no name.
    (sort (remove nil
                  (directory (merge-pathnames "*.csv" directory) :resolve-symlinks nil)
                  :key #'pathname-name)
          #'string< :key #'file-namestring)))

(defun symbol-name-of (path)
  "The file name of PATH without its .csv extension."
  (let ((name (sb-ext:native-namestring (make-pathname :name (pathname-name path)
                                                       :type (pathname-type path)))))
    (subseq name 0 (- (length name) (length ".csv")))))

(defun load-candles (folder)
  "A vector with the SERIES of every candle file of FOLDER, sorted by symbol."
  (let ((files (candle-files folder)))
    (unless files
      (error 'data-error :source folder :reason "no .csv file in this folder"))
    (map 'vector
         (lambda (path) (parse-candles (symbol-name-of path) (read-octets path)))
         files)))
