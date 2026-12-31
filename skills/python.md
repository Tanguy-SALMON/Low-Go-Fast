---
name: python-performance
description: Read before writing or optimising CPython code (CPU-bound loops, threads, exact floats, plugins).
---
# Python in one page
## Build (tested: CPython 3.15.3, GIL build, `./configure --enable-optimizations --with-lto`)
- No build step: `python3 -m pkg args`. Production and dev are the same command.
- Compile check: `python3 -W error -m compileall -f -q pkg tests`
- `-O` removes `assert` statements: never use `assert` for input validation.
- Free-threaded build and JIT are not the default and are not in the figures below.

## Mistakes an LLM makes
- Threads do not speed up pure-Python CPU work with the GIL: use `ProcessPoolExecutor`/`multiprocessing` (or `InterpreterPoolExecutor`).
- Process workers need an `if __name__ == '__main__':` guard and picklable, module-level functions (no closures or lambdas).
- `lazy import x` is new in 3.15, module level only: a `SyntaxError` on older Python.
- 3.15 no longer sets `__cached__`: use `__spec__.cached`.
- Mutable default arguments are shared between calls: default to `None`.
- Lambdas/closures in a loop bind late: capture with `lambda i=i:`.

## Speed
- Fix the algorithm first; profile (`profiling.sampling`, `cProfile`, `timeit`) before tuning; `profile` is deprecated in 3.15.
- Run hot code inside a function; bind fields to locals; avoid tiny helper calls in inner loops.
- Prefer C-implemented builtins (`sorted`, `map`, `operator`, `functools.reduce`); `''.join(chunks)`, not `+=`.
- Too slow: use the cores first. Measured here (CPython 3.15.2, 1 thread 189.9 s): 8 processes 40.6 s; free-threaded with 8 threads 57.8 s; Cython unchanged sources 185.7 s; mypyc 237.0 s (slower: no type annotations on the hot functions; annotate them first). Details: RESULTS.md.
- Measured (Apple M1): 185.9 s at 1 thread, 186.6 s at 8 threads (no gain); 51.4x the reference in RESULTS.md.

## Traps
- Since 3.12 `sum()` of floats is compensated: it differs in the last bits from a left-to-right loop. For a specified order use `reduce(add, xs, 0.0)`; for accuracy `math.fsum`.
- `float` is binary64, each operation separate (no fused multiply-add).
- `int` never overflows: mask 64-bit hashes with `& 0xFFFFFFFFFFFFFFFF`.
- Float division by zero raises `ZeroDivisionError`; `//` floors (`-7//2 == -4`, C gives -3).
- Compiled C/C++ extensions may fuse multiply-add on arm64: build with `-ffp-contract=off` when bits must match.
- Plugins: register as `plugin_<name>` (a module named `json` hides the real one); call `gc.collect()` after unload.
- Plugins: `__pycache__` compares size and whole-second mtime, so a fast same-size edit loads old code: set `sys.dont_write_bytecode = True`.
- Plugins: `importlib.reload` is not thread-safe (lock); old references keep old code.
- Plugins: `except Exception` misses `SystemExit`; a segfault or `os._exit` ends the host, even in a sub-interpreter. Use a child process.
- No in-process sandbox: removing builtins or audit hooks can be bypassed.
- `.pyc` only loads in the same Python version; extension modules are never unloaded.

## Check before saying done
```sh
python3 -W error -m compileall -f -q pkg tests
python3 -W error -m unittest -v
```
- Run the real program on the full input and compare output byte for byte (a reduced `step` run is not the full check).

## Sources
- python/README.md, python/backtest, python-fast/build.sh, plugins/python/{meta,result}.json, RESULTS.md, RESULTS-DETAILS.md
- https://docs.python.org/3.15/faq/programming.html , /library/functions.html , /whatsnew/3.15.html , /library/concurrent.futures.html , /library/multiprocessing.html
- https://mypyc.readthedocs.io/en/latest/performance_tips_and_tricks.html
