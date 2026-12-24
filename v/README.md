# LangBench backtest in V

The strategy backtest of `../SPEC.md`: 2,304 settings on 7 symbols of minute candles. Every unit recomputes its
indicators from the candles; nothing is cached. The results file is byte-identical to `../expected/`.

Needs V 0.5.x and, for the light build, clang. Only the V standard library is used. Run the commands from this folder.

## Build

```sh
v -o bin/langbench-none .                                         # none: V's default build (bundled TinyCC here)
v -cc clang -O1 -d build_label=light -o bin/langbench-light .     # light: clang -O1
```

- `-cc clang` is needed: `v -O1` alone keeps TinyCC, which accepts `-O1` but does not optimise.
- `-d build_label=light` only sets the label printed on stdout.
- `backtest/indicators.v` passes `-ffp-contract=off` to clang and gcc, so no multiply-add is ever fused, and each
  floating point operation is its own statement. Never add `-fast-math`, and do not use `-prod` (`-O3`).

## Test

```sh
v test .             # unit tests
v fmt -verify .      # formatting
v vet .
```

## Run

```sh
bin/langbench-light <data_dir> <out_file> <threads> [step]

bin/langbench-light ../data ../out/v-light.txt 10 16
cmp ../out/v-light.txt ../expected/step16.txt
```

`step` (default 1) runs only the settings with `sid % step == 0`. Exit code 2 means a wrong command line, 1 any other
error (unreadable or malformed candles, unwritable output).

## Layout

| File | Content |
|---|---|
| `main.v` | command line, timing, stdout summary |
| `backtest/candles.v` | loading, exact decimal parsing |
| `backtest/indicators.v` | EMA, ATR, RSI, regression slope, breakout channel |
| `backtest/grid.v` | the settings |
| `backtest/simulate.v` | one unit: entries, exits, costs |
| `backtest/runner.v` | units shared by the worker threads |
| `backtest/fnv.v` | FNV-1a 64 |
| `backtest/report.v` | results file, exact 6-decimal formatting |
| `*_test.v` | unit tests, next to the code they test |

The indicator and simulation loops use `@[direct_array_access]` (no bounds checks): all their arrays have the length of
the series. The loader keeps its bounds checks.
