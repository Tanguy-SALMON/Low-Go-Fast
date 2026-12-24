;;;; The results file and the comparison line (SPEC 8).

(in-package #:langbench)

(defparameter *header*
  "sid,symbol,fast,slow,slope_len,slope_min_c,brk,rsi_n,rsi_hi,kstop_t,ktgt_t,hold,trades,wins,net_bps,net_bits,hash"
  "First line of the results file.")

(defun write-unit-line (stream setting name trades wins net hash)
  "Write the line of one unit: SETTING on the symbol NAME."
  (format stream "~D,~A,~{~D,~}~D,~D,~A,~A,~A~%"
          (setting-id setting)
          name
          (list (setting-fast setting)
                (setting-slow setting)
                (setting-slope-window setting)
                (setting-slope-min-hundredths setting)
                (setting-breakout setting)
                (setting-rsi-period setting)
                (setting-rsi-high setting)
                (setting-stop-tenths setting)
                (setting-target-tenths setting)
                (setting-hold setting))
          trades
          wins
          (format-fixed-6 net)
          (hex64 (double-bits net))
          (hex64 hash)))

(defun write-results (path settings symbols results)
  "Write RESULTS to the file PATH, a native path string, replacing it."
  (with-open-file (stream (sb-ext:parse-native-namestring path)
                          :direction :output
                          :if-exists :supersede
                          :external-format :utf-8)
    (write-line *header* stream)
    (let ((unit 0))
      (loop for setting across settings
            do (loop for series across symbols
                     do (write-unit-line stream setting (series-name series)
                                         (svref (results-trades results) unit)
                                         (svref (results-wins results) unit)
                                         (aref (results-nets results) unit)
                                         (aref (results-hashes results) unit))
                        (incf unit))))))

(defun summary-line (results)
  "The totals over all units, in unit order: line 3 of the standard output."
  (let ((net 0d0)
        (hash +fnv-offset+))
    (loop for unit-net across (results-nets results)
          do (setf net (+ net unit-net)))
    (loop for unit-hash across (results-hashes results)
          do (setf hash (hash-u64 hash unit-hash)))
    (format nil "trades=~D wins=~D net_bps=~A net_bits=~A hash=~A"
            (reduce #'+ (results-trades results))
            (reduce #'+ (results-wins results))
            (format-fixed-6 net)
            (hex64 (double-bits net))
            (hex64 hash))))
