# langbench (Blood)

The backtest of [`../SPEC.md`](../SPEC.md) in Blood 0.0.22, standard library only.

## Build, test, run

From this folder, with `blood` = `~/.blood/bin/blood` (needs Clang 16+):

```sh
blood check && blood lint && blood test                          # types, lints, unit tests
blood build langbench.main --dev -o bin/langbench-none           # no optimisation
blood build langbench.light.main --opt 1 -o bin/langbench-light  # light optimisation

bin/langbench-light ../data ../out/blood-light.txt 10 16         # <data_dir> <out_file> <threads> [step]
./verify.sh                                                      # all of the above, compared with ../expected
./verify.sh full                                                 # also step 1 (light build, 10 threads)
```

Create `bin/` first (`mkdir -p bin`). Exit codes: 0 done, 1 bad data or I/O error, 2 wrong command line.

Blood has no build-mode constant, so each build has its own entry, which only sets the `build=` label.
Build each entry with the flags shown, or the label is wrong.

## Layout

| File | Content |
|---|---|
| `package.blood` | manifest |
| `src/main.blood` | the two entries |
| `src/app.blood` | command line, timing, stdout |
| `src/candles.blood` | file listing and exact parsing (SPEC 3) |
| `src/indicators.blood` | EMA, ATR, RSI, slope, channel (SPEC 4) |
| `src/simulation.blood` | one unit: indicators, then trades (SPEC 5) |
| `src/grid.blood`, `src/runner.blood` | settings, units and workers (SPEC 6 and 7) |
| `src/fnv.blood`, `src/format.blood`, `src/report.blood` | hash, exact formatting, results file (SPEC 8) |
| `src/*_tests.blood` | unit tests |

## Notes

- **Floating point:** each product has its own `let`; Blood does not fuse operations. Neither build passes a fast-math flag.
- **Work:** every unit recomputes every indicator. Only the candles are shared; each worker reuses its scratch columns.
- **Threads:** N workers claim units from an atomic counter. The calling thread is worker 0, so N - 1 threads are started, and
  none for N = 1. Blood's pool runs at most as many workers at once as there are CPUs, and `run_workers` at most 64.
- **Checks:** integer overflow and array bounds stay checked in both builds (the language default).
- **Formatter:** Blood 0.0.22 has none (`blood fmt` answers "formatting is not implemented yet").
