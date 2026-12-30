;;;; Build script:  sbcl --dynamic-space-size 16GB --script build.lisp none|light|test
;;;;
;;;;   none   (speed 0) (safety 1) (debug 1)  -> ../out/lisp-none/langbench
;;;;   light  (speed 1) (safety 1)            -> ../out/lisp-light/langbench
;;;;   test   the light policy, runs the unit tests; no executable
;;;;
;;;; Any compiler warning, style warnings included, stops the build. Each build has its own
;;;; FASL folder, because a FASL keeps the policy it was compiled with.

(require :asdf)

(defpackage #:langbench-build
  (:use #:common-lisp))

(in-package #:langbench-build)

(defparameter *source-folder* (uiop:pathname-directory-pathname *load-truename*))

(defun policy-for (build)
  "The optimisation qualities of BUILD, a string; NIL when the build is unknown."
  (cond ((equal build "none") '((speed 0) (safety 1) (debug 1)))
        ((equal build "max") '((speed 3) (safety 1)))
        ((member build '("light" "test") :test #'equal) '((speed 1) (safety 1)))))

(defun output-folder (build)
  "The absolute folder that receives everything BUILD produces."
  (merge-pathnames (format nil "out/lisp-~A/" build)
                   (uiop:pathname-parent-directory-pathname *source-folder*)))

(defun prepare (build)
  "Set the compiler policy, the FASL folder and the warnings-are-errors rule for BUILD."
  (proclaim `(optimize ,@(policy-for build)))
  (setf uiop:*compile-file-warnings-behaviour* :error
        uiop:*compile-file-failure-behaviour* :error)
  (flet ((tree (folder) (merge-pathnames uiop:*wild-path* folder)))
    (asdf:initialize-output-translations
     `(:output-translations
       :ignore-inherited-configuration
       (,(tree *source-folder*)
        ,(tree (merge-pathnames "fasl/" (output-folder build)))))))
  (asdf:load-asd (merge-pathnames "langbench.asd" *source-folder*)))

(defun save-executable (build)
  "Load the system and dump it as the executable of BUILD. Does not return."
  (asdf:load-system "langbench")
  (setf (symbol-value (uiop:find-symbol* "*BUILD-LABEL*" "LANGBENCH")) build)
  (let ((target (merge-pathnames "langbench" (output-folder build))))
    (format t "~&policy ~S~%writing ~A~%" (policy-for build) (uiop:native-namestring target))
    (sb-ext:save-lisp-and-die target
                              :executable t
                              :save-runtime-options t
                              :toplevel (uiop:find-symbol* "MAIN" "LANGBENCH"))))

(let* ((arguments (uiop:command-line-arguments))
       (build (first (last arguments))))
  (unless (policy-for build)
    (write-line "usage: sbcl --dynamic-space-size 16GB --script build.lisp none|light|test"
                *error-output*)
    (sb-ext:exit :code 2 :abort t))
  (prepare build)
  (if (equal build "test")
      (asdf:test-system "langbench")
      (save-executable build)))
