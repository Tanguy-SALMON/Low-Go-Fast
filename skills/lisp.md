---
name: lisp-performance
description: Read before writing or optimising Common Lisp for SBCL (declarations, build script, threads, fasl plugins).
---
# Common Lisp (SBCL) in one page
## Build (tested: SBCL 2.6.11, arm64 macOS)
- Production: `(proclaim '(optimize (speed 3) (safety 1)))` before compiling, then `sb-ext:save-lisp-and-die` with `:executable t :save-runtime-options t :toplevel #'main`.
- Run the build: `sbcl --dynamic-space-size 16GB --script build.lisp max` (speed 3; `light` is speed 1). The script is this repository's own, not an SBCL tool.
- Debug: `(speed 0) (safety 1) (debug 1)`; still typed native code (6.48 s vs 4.54 s, M1).
- `speed 3` gave no gain over `speed 1` here (4.54 s both). Keep `safety 1`; `safety 0` drops checks.

## Mistakes an LLM makes (all 3 compiler errors here were in the build script)
- Two source files mapped to one fasl: `The name "X" does not designate any package`. Keep the folder tree in ASDF output translations.
- `Could not save core ... No such file or directory`: create the output folder (`ensure-directories-exist`) before saving.
- Each optimisation policy needs its own fasl folder: a fasl keeps the policy it was compiled with.
- Make warnings fatal: set `uiop:*compile-file-warnings-behaviour*` and `*compile-file-failure-behaviour*` to `:error`.
- Float literals are `1d0`, not `1.0` (single float by default).

## Speed
- Specialised arrays: `(simple-array double-float (*))` built with `:element-type`; declare it on arguments.
- Declare types of loop indexes and float accumulators (`loop for i of-type fixnum`, `(declare (type double-float sum))`).
- `(declaim (inline f))` before the `defun` of tiny hot helpers.
- Compile with speed and read the efficiency notes; fix boxing and generic arithmetic they report.
- Profile first: `(require :sb-sprof)` (statistical), `sb-profile` (exact, per function); inspect with `disassemble`.
- `dynamic-extent` allocates on the stack; SBCL trusts it without checking.

## Traps
- SBCL emits separate multiply and add here: no FMA.
- Float traps: overflow or invalid signals an error; for IEEE infinities wrap with `sb-int:with-float-traps-masked`, inside each thread.
- Threads: `sb-thread:make-thread` / `join-thread`; handle errors inside the thread; hand out work with `sb-ext:atomic-incf`.
- A process started by a tool can inherit a Mach exception port: GC (`brk`), errors and float traps then spin at 100% CPU with no message. A large `--dynamic-space-size` only avoids GC; for error tests, run outside that tool.
- Executables need `(sb-ext:disable-debugger)` and explicit exit codes.
- A fasl loads only in the exact SBCL version that wrote it; ship source if versions differ.
- Plugins: catch `serious-condition` (stack exhaustion is not an `error`); give each plugin its own package; do not compile or load in parallel.
- A memory fault is caught but the image may be corrupted; `(sb-ext:exit)` in a plugin ends the host. No sandbox.

## Check before saying done
```sh
sbcl --dynamic-space-size 16GB --script build.lisp test
sbcl --dynamic-space-size 16GB --script build.lisp light
```
- Both without a warning; run the produced executable, not only the tests.

## Sources
- lisp/README.md, lisp/build.lisp, lisp/src/, plugins/lisp/{meta,result}.json, REPORT.md, RESULTS.md
- https://www.sbcl.org/manual/ (downloaded copy: Efficiency, Profiling, Fasl Format)
