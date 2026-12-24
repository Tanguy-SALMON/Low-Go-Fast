# Strategy backtest in Sweat

Implementation of `../SPEC.md` in [Sweat](https://sweat.sh) 1.2.4 (macOS arm64 SDK, installed in `~/.local/sweat`).
Only the standard library is used; `unsafe` is forbidden in `sweat.json`.

## Layout

| File | Content |
|---|---|
| `src/main.swt` | command line, timing, 4 summary lines |
| `src/grid.swt` | the 2,304 settings, `step` selection |
| `src/candles.swt` | file listing, exact decimal parser |
| `src/indicators.swt` | EMA, ATR, RSI, slope, channel |
| `src/simulate.swt` | one unit: indicators, then the trades |
| `src/runner.swt` | worker threads and result slots |
| `src/report.swt` | results file, totals, number formats |
| `src/fnv.swt` | FNV-1a 64 |

Tests are inline `test` blocks in each file.

## Commands

```sh
SWEAT=~/.local/sweat/sweat-1.2.4-macos-aarch64/bin/sweat
$SWEAT fmt . --check
$SWEAT lint .
$SWEAT test . --human
$SWEAT build . -o bin/backtest-none
$SWEAT build . --release -o bin/backtest-light
bin/backtest-light ../data ../out/sweat-light.txt 10 16
cmp ../out/sweat-light.txt ../expected/step16.txt
```

## Notes

- **The two builds are the same program.** In Sweat 1.2.4 `sweat build` already optimises; `--release` selects the
  mode that is the default, and the two files are byte-identical. Only `--no-opt` (not used here) turns it off.
- The build label on the first output line is the suffix of the program name, because the language has no
  build-mode constant: keep the names `backtest-none` and `backtest-light`.
- `threads = N` starts N - 1 threads and uses the main thread as the Nth worker (`std.thread.parallel_collect`).
  Workers take units from a shared atomic counter; each returns its results, which the main thread puts in unit order.
- Products are not fused with additions: the compiler emits fused operations only with `--fast-math`.
- `net_bps` uses `std.math.fmt_f64`; the test vectors of SPEC 8.4 are in `src/report.swt`.
