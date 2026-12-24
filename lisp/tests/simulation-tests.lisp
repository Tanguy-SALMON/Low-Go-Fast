;;;; Tests of the grid, the hash and the trading rules.

(in-package #:langbench-tests)

(deftest grid.size (length (langbench::make-grid)) 2304)

(deftest grid.order
    (let ((grid (langbench::make-grid)))
      (values (langbench::setting-hold (svref grid 0))
              (langbench::setting-hold (svref grid 1))
              (langbench::setting-target-tenths (svref grid 2))
              (langbench::setting-fast (svref grid 768))
              (langbench::setting-id (svref grid 2303))))
  60 240 40 10 2303)

(deftest grid.step
    (let ((settings (langbench::select-settings (langbench::make-grid) 16)))
      (values (length settings) (langbench::setting-id (svref settings 143))))
  144 2288)

(deftest hash.fnv-reference
    ;; Published FNV-1a 64 value of the string "a".
    (langbench::hash-octet langbench::+fnv-offset+ (char-code #\a))
  #xaf63dc4c8601ec8c)

(deftest hash.u64-is-little-endian
    (= (langbench::hash-u64 langbench::+fnv-offset+ #x0201)
       (reduce #'langbench::hash-octet '(1 2 0 0 0 0 0 0)
               :initial-value langbench::+fnv-offset+))
  t)

(defun exit-of (side open high low close &optional last-bar-p)
  "Exit of a position with a distance of 10 to the stop and the target, around 100."
  (multiple-value-list
   (langbench::exit-fill side open high low close
                         (if (= side 1) 90d0 110d0) (if (= side 1) 110d0 90d0)
                         last-bar-p)))

(deftest exit.long
    (list (exit-of 1 89d0 99d0 88d0 95d0)
          (exit-of 1 100d0 111d0 89d0 95d0)
          (exit-of 1 112d0 113d0 100d0 105d0)
          (exit-of 1 100d0 111d0 99d0 105d0)
          (exit-of 1 100d0 101d0 99d0 100.5d0 t)
          (exit-of 1 100d0 101d0 99d0 100.5d0))
  ((t 89d0) (t 90d0) (t 112d0) (t 110d0) (t 100.5d0) (nil 0d0)))

(deftest exit.short
    (list (exit-of -1 111d0 112d0 99d0 105d0)
          (exit-of -1 100d0 111d0 89d0 95d0)
          (exit-of -1 88d0 100d0 87d0 95d0)
          (exit-of -1 100d0 101d0 89d0 95d0)
          (exit-of -1 100d0 101d0 99d0 100.5d0 t)
          (exit-of -1 100d0 101d0 99d0 100.5d0))
  ((t 111d0) (t 110d0) (t 88d0) (t 90d0) (t 100.5d0) (nil 0d0)))

(deftest net-return.both-sides
    (values (langbench::net-return 1 100d0 101d0)
            (langbench::net-return -1 100d0 101d0))
  90d0 -110d0)

(deftest simulate.too-few-bars
    ;; Fewer bars than the warm-up: no trade, and the hash of nothing.
    (let* ((prices (doubles 1 2 3))
           (series (langbench::make-series :name "TEST" :opens prices :highs prices
                                           :lows prices :closes prices))
           (setting (svref (langbench::make-grid) 0))
           (scratch (langbench::make-scratch 3)))
      (langbench::compute-indicators scratch series setting)
      (langbench::simulate series setting scratch))
  0 0 0d0 #xcbf29ce484222325)
