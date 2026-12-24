;;;; System definitions of the LangBench backtest.

(defsystem "langbench"
  :description "LangBench strategy backtest (see ../SPEC.md), standard SBCL only."
  :version "1.0.0"
  :pathname "src/"
  :serial t
  :components ((:file "package")
               (:file "types")
               (:file "number-format")
               (:file "candles")
               (:file "indicators")
               (:file "grid")
               (:file "simulation")
               (:file "runner")
               (:file "report")
               (:file "main"))
  :in-order-to ((test-op (test-op "langbench/tests"))))

(defsystem "langbench/tests"
  :description "Unit tests of langbench, on the sb-rt framework shipped with SBCL."
  :depends-on ("langbench" "sb-rt")
  :pathname "tests/"
  :serial t
  :components ((:file "package")
               (:file "helpers")
               (:file "number-format-tests")
               (:file "candles-tests")
               (:file "indicators-tests")
               (:file "simulation-tests")
               (:file "main-tests"))
  :perform (test-op (operation component)
             (declare (ignore operation component))
             (unless (uiop:symbol-call "SB-RT" "DO-TESTS")
               (error "langbench: some unit tests failed"))))
