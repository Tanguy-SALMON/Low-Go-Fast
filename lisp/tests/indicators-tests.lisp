;;;; Tests of the indicators against values worked out by hand.

(in-package #:langbench-tests)

(deftest ema.values
    ;; Seed (1 + 2 + 3) / 3 = 2, alpha = 0.5.
    (langbench::fill-ema (scratch-vector 5) (doubles 1 2 3 6 4) 3)
  #(-1d0 -1d0 2d0 4d0 4d0))

(deftest ema.too-few-bars
    (langbench::fill-ema (scratch-vector 2) (doubles 1 2) 3)
  #(-1d0 -1d0))

(deftest true-range.three-cases
    (list (langbench::true-range 12d0 10d0 11d0)
          (langbench::true-range 12d0 10d0 7d0)
          (langbench::true-range 12d0 10d0 14d0))
  (2d0 5d0 4d0))

(deftest atr.seed-and-smoothing
    ;; True range 2 on bars 1 to 14, then 16: (2 * 13 + 16) / 14 = 3.
    (let* ((closes (apply #'doubles (loop repeat 16 collect 10)))
           (highs (apply #'doubles (append (loop repeat 15 collect 11) '(18))))
           (lows (apply #'doubles (append (loop repeat 15 collect 9) '(2))))
           (atr (langbench::fill-atr (scratch-vector 16) highs lows closes)))
      (subseq atr 13))
  #(-1d0 2d0 3d0))

(deftest rsi.values
    ;; Averages (1, 0.5), then (0.5, 1.25): 100 - 100 / 3 and 100 - 100 / 1.4.
    (close-to-p (list -1d0 -1d0 (/ 200d0 3d0) (/ 200d0 7d0))
                (langbench::fill-rsi (scratch-vector 4) (doubles 10 12 11 9) 2))
  t)

(deftest rsi.no-loss
    (list (langbench::rsi-value 0d0 0d0)
          (langbench::rsi-value 1d0 0d0)
          (langbench::rsi-value 0d0 1d0))
  (50d0 100d0 0d0))

(deftest slope.weights (langbench::slope-weights 4) #(-1.5d0 -0.5d0 0.5d0 1.5d0))

(deftest slope.straight-line
    ;; One unit per bar: 10000 / close bps.
    (close-to-p (list -1d0 -1d0 (/ 10000d0 102d0) (/ 10000d0 103d0))
                (langbench::fill-slope (scratch-vector 4) (doubles 100 101 102 103) 3))
  t)

(deftest channel.excludes-current-bar
    (multiple-value-list
     (langbench::fill-channel (scratch-vector 5) (scratch-vector 5)
                              (doubles 5 7 6 9 1) (doubles 4 3 5 2 0) 2))
  (#(-1d0 -1d0 7d0 7d0 9d0) #(-1d0 -1d0 3d0 3d0 2d0)))
