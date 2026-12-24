;;;; The grid of settings (SPEC 6).

(in-package #:langbench)

(defstruct setting
  "One combination of the grid. Field meanings and units are those of SPEC 6."
  (id 0 :type index :read-only t)
  (fast 0 :type index :read-only t)
  (slow 0 :type index :read-only t)
  (slope-window 0 :type index :read-only t)
  (slope-min-hundredths 0 :type index :read-only t)
  (breakout 0 :type index :read-only t)
  (rsi-period 0 :type index :read-only t)
  (rsi-high 0 :type index :read-only t)
  (stop-tenths 0 :type index :read-only t)
  (target-tenths 0 :type index :read-only t)
  (hold 0 :type index :read-only t))

(defmacro do-product (bindings &body body)
  "Run BODY for every combination of BINDINGS, each (variable list); the last varies fastest."
  (if bindings
      `(dolist ,(first bindings)
         (do-product ,(rest bindings) ,@body))
      `(progn ,@body)))

(defun make-grid ()
  "A vector of every setting; a setting's id is its position."
  (let ((settings '())
        (id 0))
    (do-product ((fast '(5 10 20))
                 (slow '(50 100 200))
                 (slope-window '(20 40))
                 (slope-min-hundredths '(10 40))
                 (breakout '(20 40))
                 (rsi-period '(9 14))
                 (rsi-high '(70 80))
                 (stop-tenths '(15 25))
                 (target-tenths '(20 40))
                 (hold '(60 240)))
      (push (make-setting :id id
                          :fast fast
                          :slow slow
                          :slope-window slope-window
                          :slope-min-hundredths slope-min-hundredths
                          :breakout breakout
                          :rsi-period rsi-period
                          :rsi-high rsi-high
                          :stop-tenths stop-tenths
                          :target-tenths target-tenths
                          :hold hold)
            settings)
      (incf id))
    (coerce (nreverse settings) 'simple-vector)))

(defun select-settings (grid step)
  "The settings of GRID whose id is a multiple of STEP, in order."
  (remove-if-not (lambda (setting) (zerop (mod (setting-id setting) step))) grid))
