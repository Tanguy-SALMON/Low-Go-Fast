;;;; One unit of work: every indicator, then the bar by bar simulation (SPEC 5).

(in-package #:langbench)

;;; FNV-1a hash (SPEC 8.3).

(defconstant +fnv-offset+ #xcbf29ce484222325 "Hash of no byte at all.")
(defconstant +fnv-prime+ #x100000001b3 "Multiplier applied after each byte.")

(declaim (inline hash-octet hash-u64 hash-trade))

(defun hash-octet (hash octet)
  "HASH after one more byte."
  (declare (type u64 hash) (type (unsigned-byte 8) octet))
  (ldb (byte 64 0) (* (logxor hash octet) +fnv-prime+)))

(defun hash-u64 (hash value)
  "HASH after the 8 bytes of VALUE, lowest byte first."
  (declare (type u64 hash value))
  (loop repeat 8
        do (setf hash (hash-octet hash (ldb (byte 8 0) value))
                 value (ash value -8)))
  hash)

(defun hash-trade (hash entry-bar exit-bar side)
  "HASH after one trade; the side byte is 1 for a long and 2 for a short."
  (declare (type u64 hash) (type index entry-bar exit-bar) (type (integer -1 1) side))
  (hash-octet (hash-u64 (hash-u64 hash entry-bar) exit-bar)
              (if (= side 1) 1 2)))

;;; Scratch memory.

(defstruct (scratch (:constructor %make-scratch))
  "The indicator arrays of one worker, overwritten by each unit."
  (fast (make-f64-vector 0) :type f64-vector :read-only t)
  (slow (make-f64-vector 0) :type f64-vector :read-only t)
  (atr (make-f64-vector 0) :type f64-vector :read-only t)
  (rsi (make-f64-vector 0) :type f64-vector :read-only t)
  (slope (make-f64-vector 0) :type f64-vector :read-only t)
  (upper (make-f64-vector 0) :type f64-vector :read-only t)
  (lower (make-f64-vector 0) :type f64-vector :read-only t))

(defun make-scratch (bars)
  "Indicator arrays for a symbol of at most BARS bars."
  (flet ((vector-of-bars () (make-f64-vector bars)))
    (%make-scratch :fast (vector-of-bars)
                   :slow (vector-of-bars)
                   :atr (vector-of-bars)
                   :rsi (vector-of-bars)
                   :slope (vector-of-bars)
                   :upper (vector-of-bars)
                   :lower (vector-of-bars))))

(defun compute-indicators (scratch series setting)
  "Fill SCRATCH with every indicator of SETTING over SERIES. Nothing is reused."
  (let ((highs (series-highs series))
        (lows (series-lows series))
        (closes (series-closes series)))
    (fill-ema (scratch-fast scratch) closes (setting-fast setting))
    (fill-ema (scratch-slow scratch) closes (setting-slow setting))
    (fill-atr (scratch-atr scratch) highs lows closes)
    (fill-rsi (scratch-rsi scratch) closes (setting-rsi-period setting))
    (fill-slope (scratch-slope scratch) closes (setting-slope-window setting))
    (fill-channel (scratch-upper scratch) (scratch-lower scratch)
                  highs lows (setting-breakout setting))
    scratch))

;;; Trading rules.

(defconstant +cost-bps+ 10d0 "Round-trip cost: 3 bps fee and 2 bps slippage per side.")

(declaim (inline exit-fill net-return))

(defun exit-fill (side open high low close stop target last-bar-p)
  "Whether a position closes on this bar, and its exit price.
The stop is checked before the target, so a bar that touches both exits at the stop.
LAST-BAR-P is true when the time limit or the end of the data closes the position."
  (declare (type (integer -1 1) side)
           (type double-float open high low close stop target))
  (if (= side 1)
      (cond ((<= open stop) (values t open))
            ((<= low stop) (values t stop))
            ((>= open target) (values t open))
            ((>= high target) (values t target))
            (last-bar-p (values t close))
            (t (values nil 0d0)))
      (cond ((>= open stop) (values t open))
            ((>= high stop) (values t stop))
            ((<= open target) (values t open))
            ((<= low target) (values t target))
            (last-bar-p (values t close))
            (t (values nil 0d0)))))

(defun net-return (side entry exit)
  "Return of one trade in bps of its entry price, after costs."
  (declare (type (integer -1 1) side) (type double-float entry exit))
  (let* ((move (if (= side 1) (- exit entry) (- entry exit)))
         (relative (/ move entry))
         (gross (* relative 10000d0)))
    (- gross +cost-bps+)))

(defun warm-up (setting)
  "The first bar on which every indicator of SETTING is valid."
  (max (1- (setting-slow setting))
       (1- (setting-fast setting))
       +atr-period+
       (setting-rsi-period setting)
       (1- (setting-slope-window setting))
       (setting-breakout setting)))

(defun simulate (series setting scratch)
  "Trade SERIES with SETTING, whose indicators are in SCRATCH.
A signal on the close of a bar fills at the next open; a bar first manages the open position,
then may signal again. Return the trades, the wins, the net in bps and the trade hash."
  (let* ((opens (series-opens series))
         (highs (series-highs series))
         (lows (series-lows series))
         (closes (series-closes series))
         (fast (scratch-fast scratch))
         (slow (scratch-slow scratch))
         (atr (scratch-atr scratch))
         (rsi (scratch-rsi scratch))
         (slope (scratch-slope scratch))
         (upper (scratch-upper scratch))
         (lower (scratch-lower scratch))
         (count (length closes))
         (warm (warm-up setting))
         (hold (setting-hold setting))
         (slope-min (/ (float (setting-slope-min-hundredths setting) 1d0) 100d0))
         (rsi-ceiling (float (setting-rsi-high setting) 1d0))
         (rsi-floor (float (- 100 (setting-rsi-high setting)) 1d0))
         (stop-factor (/ (float (setting-stop-tenths setting) 1d0) 10d0))
         (target-factor (/ (float (setting-target-tenths setting) 1d0) 10d0))
         ;; Position: side is 0 when flat, 1 when long, -1 when short.
         (side 0)
         (entry-bar 0)
         (entry 0d0)
         (stop 0d0)
         (target 0d0)
         ;; Totals.
         (trades 0)
         (wins 0)
         (net 0d0)
         (hash +fnv-offset+))
    (declare (type (integer -1 1) side)
             (type index count warm hold entry-bar trades wins)
             (type double-float slope-min rsi-ceiling rsi-floor stop-factor target-factor
                   entry stop target net)
             (type u64 hash))
    (flet ((signal-at (i)
             ;; The side to take after the close of bar I; 0 for none.
             (declare (type index i))
             (cond ((and (> (aref fast i) (aref slow i))
                         (> (aref slope i) slope-min)
                         (< (aref rsi i) rsi-ceiling)
                         (> (aref closes i) (aref upper i)))
                    1)
                   ((and (< (aref fast i) (aref slow i))
                         (< (aref slope i) (- slope-min))
                         (> (aref rsi i) rsi-floor)
                         (< (aref closes i) (aref lower i)))
                    -1)
                   (t 0))))
      (declare (inline signal-at))
      (dotimes (i count)
        ;; Step 1: manage the open position on this bar.
        (unless (zerop side)
          (multiple-value-bind (closed exit)
              (exit-fill side
                         (aref opens i) (aref highs i) (aref lows i) (aref closes i)
                         stop target
                         (or (>= (1+ (- i entry-bar)) hold) (= i (1- count))))
            (declare (type double-float exit))
            (when closed
              (let ((result (net-return side entry exit)))
                (incf trades)
                (when (> result 0d0) (incf wins))
                (setf net (+ net result)
                      hash (hash-trade hash entry-bar i side)
                      side 0)))))
        ;; Step 2: signal on the close, filled at the next open.
        (when (and (zerop side)
                   (>= i warm)
                   (< i (1- count))
                   (> (aref atr i) 0d0))
          (setf side (signal-at i))
          (unless (zerop side)
            (let ((stop-distance (* stop-factor (aref atr i)))
                  (target-distance (* target-factor (aref atr i))))
              (setf entry-bar (1+ i)
                    entry (aref opens entry-bar))
              (if (= side 1)
                  (setf stop (- entry stop-distance)
                        target (+ entry target-distance))
                  (setf stop (+ entry stop-distance)
                        target (- entry target-distance))))))))
    (values trades wins net hash)))
