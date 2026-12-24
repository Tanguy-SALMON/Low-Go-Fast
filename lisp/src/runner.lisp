;;;; Running the units on one or several threads (SPEC 6 and 7).

(in-package #:langbench)

(defstruct (results (:constructor %make-results))
  "One slot per run unit, in unit order. A worker writes only the slots of its own units."
  (trades (make-array 0) :type simple-vector :read-only t)
  (wins (make-array 0) :type simple-vector :read-only t)
  (nets (make-f64-vector 0) :type f64-vector :read-only t)
  (hashes (make-array 0 :element-type 'u64) :type (simple-array u64 (*)) :read-only t))

(defun make-results (units)
  "Empty results for UNITS units."
  (%make-results :trades (make-array units :initial-element 0)
                 :wins (make-array units :initial-element 0)
                 :nets (make-f64-vector units)
                 :hashes (make-array units :element-type 'u64 :initial-element 0)))

(defstruct counter
  "The number of units already handed out, shared by the workers."
  (value 0 :type sb-ext:word))

(defun run-unit (unit settings symbols scratch results)
  "Compute run unit UNIT: setting UNIT / nsym, symbol UNIT mod nsym."
  (declare (type index unit) (type simple-vector settings symbols))
  (multiple-value-bind (setting-index symbol-index) (floor unit (length symbols))
    (let ((setting (svref settings setting-index))
          (series (svref symbols symbol-index)))
      (compute-indicators scratch series setting)
      (multiple-value-bind (trades wins net hash) (simulate series setting scratch)
        (setf (svref (results-trades results) unit) trades
              (svref (results-wins results) unit) wins
              (aref (results-nets results) unit) net
              (aref (results-hashes results) unit) hash)))))

(defun work (counter units settings symbols results)
  "Take the next unit from COUNTER until all UNITS are done."
  (let ((scratch (make-scratch (reduce #'max symbols :key #'series-count))))
    ;; Plain IEEE arithmetic: an overflow gives an infinity instead of an SBCL trap.
    (sb-int:with-float-traps-masked (:overflow :invalid :divide-by-zero :inexact)
      (loop for unit = (sb-ext:atomic-incf (counter-value counter))
            while (< unit units)
            do (run-unit unit settings symbols scratch results)))))

(defun run-on-threads (threads function)
  "Call FUNCTION on THREADS new threads and wait for all; signal the first error again here."
  (let* ((workers (loop for number from 1 to threads
                        collect (sb-thread:make-thread
                                 (lambda ()
                                   (handler-case (progn (funcall function) nil)
                                     (error (condition) condition)))
                                 :name (format nil "worker ~D" number))))
         (failures (remove nil (mapcar #'sb-thread:join-thread workers))))
    (when failures
      (error (first failures)))))

(defun run-units (settings symbols threads)
  "The RESULTS of every one of SETTINGS on every one of SYMBOLS, both vectors.
With one thread the units run in order on the calling thread."
  (let* ((units (* (length settings) (length symbols)))
         (results (make-results units))
         (counter (make-counter)))
    (flet ((worker () (work counter units settings symbols results)))
      (if (= threads 1)
          (worker)
          (run-on-threads threads #'worker)))
    results))
