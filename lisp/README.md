# LangBench in Common Lisp (SBCL)

The backtest of `../SPEC.md`, written for SBCL 2.6.11 (arm64 macOS) with nothing but what ships
with it: ASDF builds the system, `sb-rt` runs the tests.

## Commands

Run them from this folder.

```sh
export SBCL_HOME=$HOME/.local/sbcl/lib/sbcl
SBCL=$HOME/.local/sbcl/bin/sbcl

$SBCL --dynamic-space-size 16GB --script build.lisp none    # ../out/lisp-none/langbench
$SBCL --dynamic-space-size 16GB --script build.lisp light   # ../out/lisp-light/langbench
$SBCL --dynamic-space-size 16GB --script build.lisp test    # unit tests, exit code 1 on a failure

# <data_dir> <out_file> <threads> [step]
../out/lisp-light/langbench ../data ../out/lisp-light/step16.txt 10 16
cmp ../out/lisp-light/step16.txt ../expected/step16.txt
```

| Build | Policy |
|---|---|
| `none` | `(optimize (speed 0) (safety 1) (debug 1))` |
| `light` | `(optimize (speed 1) (safety 1))` |

Any compiler warning or style warning stops a build. Exit codes of the program: 0 success, 1 bad
data or I/O error, 2 bad command line, 130 interrupted.

## Layout

| Path | Content |
|---|---|
| `langbench.asd` | ASDF systems `langbench` and `langbench/tests` |
| `build.lisp` | build script: policy, FASL folder, executable |
| `src/types.lisp` | shared types |
| `src/number-format.lisp` | exact 6-decimal text and bits of a double |
| `src/candles.lisp` | candle files and their strict parser |
| `src/indicators.lisp` | EMA, ATR, RSI, regression slope, breakout channel |
| `src/grid.lisp` | the 2,304 settings |
| `src/simulation.lisp` | FNV-1a hash, trading rules, one unit |
| `src/runner.lisp` | units on one or several threads |
| `src/report.lisp` | results file and totals |
| `src/main.lisp` | command line, timing, exit codes |
| `tests/` | unit tests |

## Notes

- Every indicator is computed again for every unit; only the candles are shared.
- SBCL emits separate multiply and add instructions, so no product is fused with a sum.
- `--dynamic-space-size 16GB` reserves address space, not memory; the executable keeps it. SBCL
  collects garbage after allocating 5% of that size, here about 800 MB, which a run does not reach
  (the full grid peaks near 210 MB).
  This matters when the program is started by a tool whose children inherit a Mach exception port
  that swallows breakpoints: SBCL starts an automatic collection with a `brk` instruction, and
  would then spin forever. Without such a port the default size should do; that was not tested.
