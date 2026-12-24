# LangBench backtest in Nim

Implementation of `../SPEC.md` with the Nim standard library only (Nim 2.4.4, clang backend).

## Build

Run from this folder. Each build keeps its own cache folder under `build/`.

```bash
# none: debug build, no optimiser (clang -O0), every runtime check, stack traces
nim c --nimcache:build/cache/none -o:build/none/langbench src/langbench.nim

# light: -d:release with clang -O1 (set in nim.cfg instead of Nim's default -O3);
# bounds and overflow checks stay on
nim c -d:release --nimcache:build/cache/light -o:build/light/langbench src/langbench.nim
```

`nim.cfg` passes `-ffp-contract=off` in both builds: clang on arm64 otherwise fuses `a*b + c`, which SPEC section 2
forbids.

## Test

```bash
nim c -r --nimcache:build/cache/test -o:build/test/tall tests/tall.nim
```

`nimble test` runs the same command where nimble is installed.

## Run

```bash
build/light/langbench ../data ../out/nim-light-step16.txt 10 16
cmp ../out/nim-light-step16.txt ../expected/step16.txt
```

Arguments: `<data_dir> <out_file> <threads> [step]`. Exit codes: 0 success, 1 loading or writing failure, 2 invalid
command line.

## Layout

| File | Content |
|---|---|
| `src/langbench.nim` | command line, timing, stdout |
| `src/langbench/parsing.nim` | strict integer and price parsing |
| `src/langbench/candles.nim` | candle files |
| `src/langbench/grid.nim` | the 2,304 settings |
| `src/langbench/indicators.nim` | EMA, ATR, RSI, slope, channel |
| `src/langbench/simulation.nim` | one setting on one symbol |
| `src/langbench/runner.nim` | main thread or worker threads |
| `src/langbench/report.nim` | results file and summary line |
| `src/langbench/numfmt.nim`, `fnv.nim` | exact 6-decimal format, hexadecimal, FNV-1a |
| `tests/` | unit tests, all run by `tall.nim` |

Workers take the next unit from an atomic counter and write only their own result slot. Every unit recomputes all its
indicators; nothing is cached between units.

Format with `nimpretty --indent:2 --maxLineLen:80 <files>`.
