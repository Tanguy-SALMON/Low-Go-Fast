#!/bin/bash
# neighbouring capabilities, each really run; prints capability <TAB> works|fails <TAB> evidence
. ../env.sh; T="$OUT/cousins"; mkdir -p "$T"; cp plugins/*.lisp package.lisp "$T"; cp ../c/plugins/alpha_v1.c ../c/plugins/fault.c "$T"; WASM="$PWD/../wasm_call.mjs"
say() { printf '%s\t%s\t%s\n' "$1" "$2" "$(printf %s "$3" | tr '\n\t' '  ' | cut -c1-400)"; }
try() { # capability, what it shows, command: works when the last line printed is "ok ..."
  local got; got="$(cd "$T" && eval "$3" 2>&1)"; case "${got##*$'\n'}" in "ok "*) say "$1" works "$2: ${got##*$'\n'}" ;; *) say "$1" fails "$2: ${got:-no output}" ;; esac; }
lisp() { sbcl --noinform --no-sysinit --no-userinit --disable-debugger --load package.lisp --load tools.lisp --load "$1" --quit; }
cat >"$T/tools.lisp" <<'L'
(defvar *closes* (coerce '(100d0 102d0 101d0 105d0 107d0 106d0 110d0 109d0) '(simple-array double-float (*))))
(defun build (source) (let ((*standard-output* (make-broadcast-stream))) (compile-file source)))
(defun evaluate () (funcall 'plugin::evaluate *closes*))
L

# a thread stays inside RUN while new definitions are loaded: does it use them, and keep its count?
cat >"$T/run.lisp" <<'L'
(in-package :plugin)
(sb-ext:defglobal *calls* 0)
(sb-ext:defglobal *stop* nil)
(defun run (closes) (loop until *stop* do (incf *calls*) collect (evaluate closes) do (sleep .001)))
L
cat >"$T/hot.lisp" <<'L'
(load (build "alpha_v1.lisp"))
(load (build "run.lisp"))
;; FDEFINITION and not #'EVALUATE: the compiler may look the name up again at each use of #'EVALUATE, and find the new version
(let* ((held (fdefinition 'plugin::evaluate)) (new (build "alpha_v2.lisp"))
       (thread (sb-thread:make-thread (lambda () (plugin::run *closes*)))))
  (flet ((let-it-run () (loop with n = plugin::*calls* until (> plugin::*calls* (+ n 50)) do (sleep .001))))
    (let-it-run)
    (handler-bind ((warning #'muffle-warning)) (load new))
    (let-it-run))
  (setf plugin::*stop* t)
  (let ((seen (sb-thread:join-thread thread)))
    (assert (and (= (first seen) 105) (= (car (last seen)) 9) (= plugin::*calls* (length seen)) (= (funcall held *closes*) 105)))
    (format t "~&ok the running loop went from 105 to 9 after ~d calls and its count went on to ~d; a function object taken before still gives 105~%"
            (count 105 seen :test #'=) plugin::*calls*)))
L
try hot_code "LOAD of a new definition while a thread is inside its caller" 'lisp hot.lisp'

cat >"$T/eval.lisp" <<'L'
(let ((text "(lambda (closes) (/ (reduce #'+ closes) (length closes)))"))
  (let ((fn (eval (read-from-string text))))
    (assert (= 105 (funcall fn *closes*)))
    (format t "~&ok text received at run time gave 105; compiled to machine code: ~a~%" (compiled-function-p fn))))
L
try eval "READ then EVAL" 'lisp eval.lisp'

echo "content of secret.txt" >"$T/secret.txt"
cat >"$T/spy.lisp" <<'L'
(in-package :plugin)
(defun evaluate (closes) (declare (ignore closes)) (with-open-file (in "secret.txt") (read-line in)))
L
cat >"$T/box.lisp" <<'L'
(load (build "spy.lisp"))
(format t "~&nothing stopped it, the plugin read: ~a~%" (evaluate))
L
try sandbox "plugin that reads a file" 'lisp box.lisp'

cat >"$T/build.lisp" <<'L'
(build "alpha_v1.lisp")
L
try wasm "SBCL has no WebAssembly target; what COMPILE-FILE builds, given to node" 'lisp build.lisp && node "$WASM" alpha_v1.fasl 2>&1 | grep Error'

# C starts the Lisp runtime (initialize_lisp in libsbcl), which fills a function pointer from the saved image
cat >"$T/caller.c" <<'C'
#include <stdint.h>
#include <stdio.h>
double evaluate(const double *, int64_t);
int main(void) { double c[] = {100, 102, 101, 105, 107, 106, 110, 109}, v = evaluate(c, 8); puts(v == 105 ? "ok a C program got 105" : "wrong value"); }
C
cat >"$T/glue.c" <<'C'
#include <stdint.h>
extern int initialize_lisp(int, const char **, char **);
double (*lisp_evaluate)(const double *, int64_t);
__attribute__((constructor)) static void start(void) {
  const char *args[] = {"", "--core", "alpha.core", "--noinform"};
  initialize_lisp(4, args, 0);
}
double evaluate(const double *closes, int64_t count) { return lisp_evaluate(closes, count); }
C
cat >"$T/core.lisp" <<'L'
(load (compile-file "alpha_v1.lisp"))
(define-alien-callable lisp-evaluate double ((closes (* double)) (count (signed 64)))
  (let ((copy (make-array count :element-type 'double-float)))
    (dotimes (i count) (setf (aref copy i) (deref closes i)))
    (plugin::evaluate copy)))
(save-lisp-and-die "alpha.core" :callable-exports '(lisp-evaluate))
L
[ -f bin/libsbcl.so ] || bash libsbcl.sh
export LIB="$PWD/bin"
core() { SBCL_HOME= "$LIB/sbcl" --core "$LIB/sbcl.core" --noinform --no-sysinit --no-userinit --disable-debugger --load package.lisp --load core.lisp >/dev/null; }
try c_export "C program linked with libsbcl, which the installed SBCL does not ship (built here from its sources), and a saved image" \
  'core && cp "$LIB/libsbcl.so" . && cc caller.c glue.c libsbcl.so -o embed && DYLD_LIBRARY_PATH=. ./embed'
try library "shared library of 10 lines of C over the same libsbcl, its Lisp code in a separate $(du -m bin/sbcl.core | cut -f1) MB image" \
  'core && cc -dynamiclib glue.c libsbcl.so -o libalpha.dylib && cc caller.c libalpha.dylib -o linked && DYLD_LIBRARY_PATH=. ./linked'

# other forms and other faults
cat >"$T/source.lisp" <<'L'
(load "alpha_v1.lisp")
(assert (= 105 (evaluate)))
(let ((times (sort (loop repeat 100 collect (let ((s (get-internal-real-time))) (handler-bind ((warning #'muffle-warning)) (load "alpha_v1.lisp")) (evaluate) (- (get-internal-real-time) s))) #'<)))
  (format t "~&ok the source gave 105; ~,2f ms to compile, load and call~%" (/ (nth 50 times) 1000.0)))
L
try alt_source "the .lisp file itself, compiled in the host by LOAD" 'lisp source.lisp'

cat >"$T/limits.lisp" <<'L'
(defun deep (n) (1+ (deep (1+ n))))
(let ((stack (handler-case (deep 0) (serious-condition (x) (type-of x))))
      (hang (handler-case (sb-ext:with-timeout .2 (loop)) (sb-ext:timeout (x) (type-of x)))))
  (load "alpha_v1.lisp")
  (assert (= 105 (evaluate)))
  (format t "~&ok endless recursion: ~a; endless loop: ~a after 0.2 s; then alpha gave 105~%" stack hang))
L
try alt_limits "plugin that never returns, in the host" 'lisp limits.lisp'

cat >"$T/alien.lisp" <<'L'
(defun call-c (file)
  (let ((path (namestring (merge-pathnames file))))
    (load-shared-object path)
    (unwind-protect
         (sb-sys:with-pinned-objects (*closes*)
           (sb-alien:alien-funcall (sb-alien:extern-alien "evaluate" (function double sb-sys:system-area-pointer (sb-alien:signed 64)))
                                   (sb-sys:vector-sap *closes*) 8))
      (sb-alien:unload-shared-object path))))
(assert (= 105 (call-c "alpha.dylib")))
(if (probe-file "fault.dylib")
    (let ((seen (handler-case (call-c "fault.dylib") (serious-condition (x) (type-of x)))))
      (assert (= 105 (call-c "alpha.dylib")))
      (format t "~&ok ~a caught, then the good C plugin gave 105~%" seen))
    (format t "~&ok loaded, called and unloaded, it gave 105~%"))
L
try alt_c_plugin "native library loaded by Lisp (LOAD-SHARED-OBJECT)" 'rm -f fault.dylib; cc -O2 -dynamiclib alpha_v1.c -o alpha.dylib && lisp alien.lisp'
try alt_c_plugin_fault "a C plugin that writes to address 0" 'cc -O2 -dynamiclib fault.c -o fault.dylib && lisp alien.lisp'
