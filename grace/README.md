# Backtest in Grace

The backtest of `../SPEC.md` in [Grace](https://grace.egoist.dev/) 0.5.6, standard library only.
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

`--release` merges `a * b + c` into one rounding, which changes the last bits, and no option turns
it off. Each product used in a sum goes through `hint.black_box`, the documented way to hide a
value from the optimizer. Bounds and division checks stay on in both builds. Signed overflow traps
are off, as in Grace by default; `--checked-arith` turns them on and gives the same results.
