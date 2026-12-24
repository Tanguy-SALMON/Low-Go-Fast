;;;; Indicators (SPEC 4). Each FILL- function writes one value per bar into a scratch array
;;;; that may be longer than the candles; entries before the first valid bar are left alone.
;;;;
;;;; Every arithmetic step is one rounded double operation, in the order the SPEC gives.
;;;; SBCL compiles * and + to separate instructions and never fuses them.

(in-package #:langbench)

(defconstant +atr-period+ 14 "Wilder period of the average true range.")

(defun fill-ema (ema closes period)
  "Exponential moving average of CLOSES, seeded by a plain mean. Valid from PERIOD - 1."
  (declare (type f64-vector ema closes) (type index period))
  (let ((count (length closes)))
    (when (>= count period)
      (let ((alpha (/ 2d0 (float (1+ period) 1d0)))
            (value 0d0))
        (declare (type double-float alpha value))
        (loop for i of-type index from 0 below period
              do (setf value (+ value (aref closes i))))
        (setf value (/ value (float period 1d0))
              (aref ema (1- period)) value)
        (loop for i of-type index from period below count
              do (let* ((distance (- (aref closes i) value))
                        (move (* alpha distance)))
                   (setf value (+ value move)
                         (aref ema i) value))))))
  ema)

(declaim (inline true-range))
(defun true-range (high low previous-close)
  "The largest of high - low and the distances of both to the previous close."
  (declare (type double-float high low previous-close))
  (let ((range (- high low))
        (above (abs (- high previous-close)))
        (below (abs (- low previous-close))))
    (when (> above range) (setf range above))
    (when (> below range) (setf range below))
    range))

(defun fill-atr (atr highs lows closes)
  "Wilder average true range over +ATR-PERIOD+ bars. Valid from +ATR-PERIOD+."
  (declare (type f64-vector atr highs lows closes))
  (let ((count (length closes))
        (period (float +atr-period+ 1d0))
        (weight (float (1- +atr-period+) 1d0))
        (value 0d0))
    (declare (type double-float period weight value))
    (flet ((range-at (i)
             (declare (type (and index (integer 1)) i))
             (true-range (aref highs i) (aref lows i) (aref closes (1- i)))))
      (declare (inline range-at))
      (when (> count +atr-period+)
        (loop for i of-type index from 1 to +atr-period+
              do (setf value (+ value (range-at i))))
        (setf value (/ value period)
              (aref atr +atr-period+) value)
        (loop for i of-type index from (1+ +atr-period+) below count
              do (let* ((weighted (* value weight))
                        (sum (+ weighted (range-at i))))
                   (setf value (/ sum period)
                         (aref atr i) value))))))
  atr)

(declaim (inline rsi-value))
(defun rsi-value (gain loss)
  "The RSI of the average GAIN and average LOSS; 50 when the price did not move."
  (declare (type double-float gain loss))
  (cond ((/= loss 0d0)
         (let* ((ratio (/ gain loss))
                (divisor (+ 1d0 ratio))
                (share (/ 100d0 divisor)))
           (- 100d0 share)))
        ((= gain 0d0) 50d0)
        (t 100d0)))

(defun fill-rsi (rsi closes period)
  "Wilder relative strength index of CLOSES. Valid from PERIOD."
  (declare (type f64-vector rsi closes) (type (and index (integer 1)) period))
  (let ((count (length closes))
        (divisor (float period 1d0))
        (weight (float (1- period) 1d0))
        (gain 0d0)
        (loss 0d0))
    (declare (type double-float divisor weight gain loss))
    (flet ((change-at (i)
             (declare (type (and index (integer 1)) i))
             (let ((change (- (aref closes i) (aref closes (1- i)))))
               (values (if (> change 0d0) change 0d0)
                       (if (< change 0d0) (- change) 0d0)))))
      (declare (inline change-at))
      (when (> count period)
        (loop for i of-type index from 1 to period
              do (multiple-value-bind (up down) (change-at i)
                   (setf gain (+ gain up)
                         loss (+ loss down))))
        (setf gain (/ gain divisor)
              loss (/ loss divisor)
              (aref rsi period) (rsi-value gain loss))
        (loop for i of-type index from (1+ period) below count
              do (multiple-value-bind (up down) (change-at i)
                   (let* ((weighted-gain (* gain weight))
                          (gain-sum (+ weighted-gain up))
                          (weighted-loss (* loss weight))
                          (loss-sum (+ weighted-loss down)))
                     (setf gain (/ gain-sum divisor)
                           loss (/ loss-sum divisor)
                           (aref rsi i) (rsi-value gain loss))))))))
  rsi)

(defun slope-weights (window)
  "The centred bar positions of a regression over WINDOW bars."
  (declare (type index window))
  (let ((half (/ (float (1- window) 1d0) 2d0))
        (weights (make-f64-vector window)))
    (dotimes (j window weights)
      (setf (aref weights j) (- (float j 1d0) half)))))

(defun fill-slope (slope closes window)
  "Slope of the regression line of the last WINDOW closes, in bps of the close per bar.
Each bar sums its whole window again, as the SPEC demands. Valid from WINDOW - 1."
  (declare (type f64-vector slope closes) (type (and index (integer 1 10000)) window))
  (let ((weights (slope-weights window))
        (variance (/ (float (* window (1- (* window window))) 1d0) 12d0)))
    (declare (type f64-vector weights) (type double-float variance))
    (loop for i of-type index from (1- window) below (length closes)
          for base of-type index from 0
          do (let ((sum 0d0))
               (declare (type double-float sum))
               (loop for j of-type index from 0 below window
                     do (let ((product (* (aref weights j) (aref closes (+ base j)))))
                          (setf sum (+ sum product))))
               (let* ((per-bar (/ sum variance))
                      (relative (/ per-bar (aref closes i))))
                 (setf (aref slope i) (* relative 10000d0))))))
  slope)

(defun fill-channel (upper lower highs lows window)
  "Highest high and lowest low of the WINDOW bars before each bar, that bar excluded.
Each bar scans its whole window again, as the SPEC demands. Valid from WINDOW."
  (declare (type f64-vector upper lower highs lows) (type index window))
  (loop for i of-type index from window below (length highs)
        for base of-type index from 0
        do (let ((highest (aref highs base))
                 (lowest (aref lows base)))
             (declare (type double-float highest lowest))
             (loop for j of-type index from (1+ base) below i
                   do (let ((high (aref highs j))
                            (low (aref lows j)))
                        (when (> high highest) (setf highest high))
                        (when (< low lowest) (setf lowest low))))
             (setf (aref upper i) highest
                   (aref lower i) lowest)))
  (values upper lower))
