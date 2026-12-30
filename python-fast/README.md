# python-fast

Compiled and multi-process variants of `../python/backtest` on CPython 3.15.2, with the GIL and free-threaded.

## Build

    sh python-fast/build.sh

Needs `uv` and both CPython 3.15.2 builds under `~/.local/pyfast/pythons` (override the root with `PYFAST`).
It copies the sources into `python-fast/build/` (not committed) and compiles four modules with mypyc and Cython,
`-O3 -ffp-contract=off`. `__main__.py` stays interpreted.

## Run

From the repository root. The last two arguments are `<threads> [step]`; use `1` or `8` threads.
Check each output with `cmp /tmp/out.txt expected/step16.txt`.

Set the interpreters first:

    GIL=~/.local/pyfast/pythons/cpython-3.15.2-macos-aarch64-none/bin/python3
    FT=~/.local/pyfast/pythons/cpython-3.15.2+freethreaded-macos-aarch64-none/bin/python3

Threads (`threads` > 1 is a thread pool):

| Variant | Command |
|---|---|
| interp, gil | `PYTHONPATH=python $GIL -m backtest data /tmp/out.txt 8 16` |
| interp, ft | `PYTHONPATH=python $FT -m backtest data /tmp/out.txt 8 16` |
| mypyc, gil | `PYTHONPATH=python-fast/build/mypyc-gil $GIL -m backtest data /tmp/out.txt 8 16` |
| mypyc, ft | `PYTHONPATH=python-fast/build/mypyc-ft $FT -m backtest data /tmp/out.txt 8 16` |
| cython, gil | `PYTHONPATH=python-fast/build/cython-gil $GIL -m backtest data /tmp/out.txt 8 16` |
| cython, ft | `PYTHONPATH=python-fast/build/cython-ft $FT -m backtest data /tmp/out.txt 8 16` |

Forked processes (`run_mp.py`: same modules, `threads` > 1 means processes):

| Variant | Command |
|---|---|
| interp, gil, processes | `PYTHONPATH=python $GIL python-fast/run_mp.py data /tmp/out.txt 8 16` |
| interp, ft, processes | `PYTHONPATH=python $FT python-fast/run_mp.py data /tmp/out.txt 8 16` |
| mypyc, gil, processes | `PYTHONPATH=python-fast/build/mypyc-gil $GIL python-fast/run_mp.py data /tmp/out.txt 8 16` |
| mypyc, ft, processes | `PYTHONPATH=python-fast/build/mypyc-ft $FT python-fast/run_mp.py data /tmp/out.txt 8 16` |
| cython, gil, processes | `PYTHONPATH=python-fast/build/cython-gil $GIL python-fast/run_mp.py data /tmp/out.txt 8 16` |
| cython, ft, processes | `PYTHONPATH=python-fast/build/cython-ft $FT python-fast/run_mp.py data /tmp/out.txt 8 16` |
