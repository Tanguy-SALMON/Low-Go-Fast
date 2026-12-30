# backtest (Python)

The LangBench backtest of `../SPEC.md`, in pure Python (standard library only), for CPython 3.15
(`~/.local/python-3.15.3/bin/python3`, default build with the GIL).

## Build

There is no build step. The `none` and `light` builds are the same command: `python3` with no flags.
Optionally check that every module compiles without warnings:

    ~/.local/python-3.15.3/bin/python3 -W error -m compileall -f -q backtest tests

## Test

    ~/.local/python-3.15.3/bin/python3 -W error -m unittest -v

## Run

From this directory:

    ~/.local/python-3.15.3/bin/python3 -m backtest ../data ../out/python-t1-step16.txt 1 16
    cmp ../out/python-t1-step16.txt ../expected/step16.txt

Arguments: `<data_dir> <out_file> <threads> [step]`. With `threads > 1` the units run on a thread pool;
with the GIL this gives no speed-up, but the output is identical.

## Layout

- `backtest/candles.py`: file listing and exact decimal parsing (SPEC 3)
- `backtest/indicators.py`: EMA, ATR, RSI, slope, channel (SPEC 4)
- `backtest/simulate.py`: settings grid, simulation, FNV-1a hash (SPEC 5, 6, 8.3)
- `backtest/output.py`: exact 6-decimal formatting and results lines (SPEC 8)
- `backtest/__main__.py`: CLI, threads, timings (SPEC 1, 7, 9)
- `tests/`: unit tests for parsing, indicators and formatting

Floats are Python `float` (IEEE binary64); CPython evaluates each operation separately, so there
is no fused multiply-add. `sum()` is avoided on floats because it is compensated since 3.12.
