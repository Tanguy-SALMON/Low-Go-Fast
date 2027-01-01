# Backtest in Grace, tuned

A faster copy of `../grace/`: the backtest of `../SPEC.md` in [Grace](https://grace.egoist.dev/) 0.5.6, standard
library only, bounds checks kept. Same output, byte for byte. It uses explicit SIMD (`f64x4`), which the C
reference does not, so its time is not a like-for-like comparison with C.
Run every command from this folder, with `grace` in the `PATH`.

## Build

```sh
mkdir -p build
grace build src/main_none.grace -o build/none   # label none: default build, -O0
grace build --release -o build/light            # label light: production build, -O3
```

Grace has no build-mode constant, so each label has its own two-line entry file.

## Run

```sh
./build/light ../data ../out/grace.txt 8 16     # <data_dir> <out_file> <threads> [step]
cmp ../out/grace.txt ../expected/step16.txt
```

Exit code: 0 on success, 1 on a data or file error, 2 on a bad command line.

## Test

```sh
grace test src/main.grace
grace test src/main.grace --release
for f in src/*.grace; do grace fmt --check "$f"; grace lint "$f"; done
```

## Layout

| File | Content |
| --- | --- |
| `src/main.grace`, `src/main_none.grace` | entry points, one per build |
| `src/app.grace` | command line, timings, summary |
| `src/candles.grace` | file loading and exact decimal parsing |
| `src/grid.grace` | the 2,304 settings |
| `src/indicators.grace` | EMA, ATR, RSI, slope, channel |
| `src/strategy.grace` | simulation of one unit |
| `src/runner.grace` | units on one or several threads |
| `src/report.grace`, `src/numfmt.grace`, `src/fnv.grace` | results file, number formatting, hash |
| `src/rounding.grace` | protection against fused multiply-add |
| `bugs/` | minimal reproductions of compiler problems |

## Fused multiply-add

`--release` merges `a * b + c` into one rounding and no option turns it off, but 0.5.6 and 0.5.7 leave
`c - a * b` alone. The indicator sums are written `x - (-a) * b`: the same bits, without `hint.black_box`.
The binary holds no fused instruction. This rests on observed compiler behaviour, not on a documented
guarantee, unlike `black_box` in `../grace/`: compare the output after every compiler change. `rounded`
(`black_box`) is still used outside the indicators.

## Float min and max

SPEC.md 2.1 forbids `min` and `max` library calls on floats, so they are written as comparisons: `if` in
scalar code, compare and `select` on `f64x4`. `math.fabs` is allowed. In 0.5.6 an `if` on `f64` compiles to a
branch, while `math.fmax` compiled to `fcsel`: this costs 0.20 s at 1 thread.

## Measurements

Apple M5, step 16, median of 7 alternating runs, whole process, other jobs running on the machine
(load average about 10). All outputs identical to `expected/`; step 1 checked at 8 threads.

| Binary | 1 thread, s | 8 threads, s |
| --- | --- | --- |
| `../grace/`, `--release` | 7.37 | 1.22 |
| this folder, 0.5.6 | 1.02 | 0.24 |
| this folder with `math.fmax`/`fmin` and `f64x4.max`/`min` (not allowed) | 0.81 | 0.20 |
| C `-O3` (Apple clang 21) | 2.04 | 0.41 |

Grace 0.5.7 built a byte-identical binary to 0.5.6 (checked before the comparisons replaced the library
calls), so it has no rows of its own.

Binary 84 KB, clean build 0.03 s (`GRACE_NO_CACHE=1`), peak memory 32 MB at 1 thread. Apple M1, median of 3: 1.48 s at 1 thread and 0.31 s at 8, against 10.49 and 1.77 s for `../grace/`.

## What each change brings

1 thread, median of 7 runs: time with only this change taken out, against 0.99 s with all of them in the same
session. The gains overlap, so they do not add up.

| Change | Without it, s |
| --- | --- |
| Channel: 8 bars at a time with `f64x4` (scalar `if` loop instead) | 4.59 |
| Slope: 16 bars at a time with `f64x4` (scalar loop instead) | 1.54 |
| Both EMAs, ATR and RSI in one pass over the bars (`indicators.recursive`) | 1.54 |
| `@hot` on the hot functions | 1.45 |
| `x - (-a) * b` in the ATR, RSI and EMA steps, in place of `black_box` | 1.41 |
| `skip_flat`: 4 bars without a signal skipped at a time, and a separate loop while a position is open | 1.14 |

## Where the time goes

`/usr/bin/sample`, step 1, 1 thread, measured with the library `min` and `max`: channel 34%, recursive indicators 27%, slope 18%, `skip_flat` 12%,
exit search 6%, rest 3%. Release binaries have no function symbols; the split comes from the addresses.

## What did not help

Measured with the library `min` and `max`, not repeated since.

| Tried | Result, s (against the same-session figure) |
| --- | --- |
| Channel on 4, 12, 16 bars at a time | 0.87, 1.14, 1.32 (0.80) |
| Channel: highest and lowest in separate loops, 8 or 16 bars | 0.86, 0.81 (0.80) |
| Slope on 8 or 24 bars at a time | 0.83, 0.80 (0.80) |
| Slope: index the weights to drop the one bounds check in the loop | 0.91 (0.83) |
| `skip_flat`: `any()` before `first_set()` | 0.85 (0.83) |
| Exit search 4 bars at a time with `f64x4` | 0.86 (0.83) |
| Breakout tested first in `signal` | 0.81 (0.80), reverted |
| Grace 0.5.7 | same binary |

No unchecked variant: no documented unchecked indexing for `Vec` was found, the channel and recursive
loops already run without bounds checks, and removing the slope one did not help. Raw memory access
(`std.mem`) was not tried.
