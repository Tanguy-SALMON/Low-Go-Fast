# LangBench backtest in Zig

Implementation of `../SPEC.md` in Zig 0.17.1, standard library only. The results file is byte-identical to the files in
`../expected/`.

## Commands

Run from this folder, with `zig` being `~/.local/zig/zig`.

```sh
# Build "none": Debug, no optimisation, safety checks on.
zig build -Doptimize=debug --prefix zig-out/none

# Build "light": ReleaseSafe, optimised with the safety checks kept.
zig build -Doptimize=safe --prefix zig-out/light

# Unit tests, in either mode.
zig build test -Doptimize=debug --summary all
zig build test -Doptimize=safe --summary all

# Format check.
zig fmt --check .

# Run: <data_dir> <out_file> <threads> [step]
zig-out/none/bin/langbench ../data ../out/zig-none-s16-t10.txt 10 16
zig-out/light/bin/langbench ../data ../out/zig-light-s1-t10.txt 10
cmp ../out/zig-light-s1-t10.txt ../expected/step1.txt
```

Zig has no optimised level lighter than ReleaseSafe. `-Doptimize=debug` and `-Doptimize=safe` are the 0.17 names of `Debug`
and `ReleaseSafe`. The two other modes (ReleaseFast and ReleaseSmall) are refused at compile time.

## Layout

| File | Content |
|---|---|
| `src/main.zig` | command line, timing, standard output |
| `src/root.zig` | root of the `langbench` module |
| `src/decimal.zig` | exact decimal parsing, formatting with 6 decimals |
| `src/candles.zig` | loading and checking the candle files |
| `src/indicators.zig` | EMA, ATR, RSI, regression slope, breakout channel |
| `src/simulation.zig` | trade simulation of one unit |
| `src/grid.zig` | the 2,304 settings |
| `src/runner.zig` | units and worker threads |
| `src/report.zig` | results file and totals |

## Notes

- Floating point: Zig's default float mode is `strict`, so products are never fused into additions. Nothing changes that mode.
- Work: every unit recomputes all its indicators from the candles; only the memory of the arrays is reused.
- Threads: `1` runs on the main thread; `N > 1` starts N workers that take units from an atomic counter.
