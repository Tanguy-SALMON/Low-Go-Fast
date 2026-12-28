# LangBench backtest in Odin

Implementation of `../SPEC.md` in Odin (release `dev-2026-12a`, `odin version` prints `dev-2026-12-nightly:0cb00f8`,
LLVM 20.1.8 bundled in the release), core library only. The results file is byte-identical to the files in `../expected/`.

## Commands

Run from this folder, with `odin` being `~/.local/odin/odin`. Odin does not create the output folder, hence the `mkdir`.

```sh
mkdir -p build/none build/light build/speed

# none: no optimisation
odin build src -o:none -define:BUILD=none -out:build/none/langbench

# light: -o:minimal, the lightest optimised level (also Odin's default)
odin build src -o:minimal -define:BUILD=light -out:build/light/langbench

# speed: -o:speed, extra build, not ranked
odin build src -o:speed -define:BUILD=speed -out:build/speed/langbench

# Unit tests (the test reading ../data must run from this folder)
odin test src

# Run: <data_dir> <out_file> <threads> [step]
build/light/langbench ../data ../out/odin-light-s16-t8.txt 8 16
cmp ../out/odin-light-s16-t8.txt ../expected/step16.txt
```

No other flag: bounds checks stay on in every build, no `-microarch`, no `-no-bounds-check`, no `-disable-assert`.
`-define:BUILD=...` only sets the label printed on stdout line 1 (`#config(BUILD, "none")` in `src/main.odin`).

## Layout

One package, `src/`:

| File | Content |
|---|---|
| `main.odin` | command line, timing, standard output |
| `candles.odin` | listing and parsing the candle files, exact decimal parse |
| `indicators.odin` | EMA, ATR, RSI, regression slope, breakout channel |
| `grid.odin` | the 2,304 settings |
| `simulation.odin` | per-worker scratch arrays, one unit (indicators then trades) |
| `runner.odin` | unit list, worker threads |
| `report.odin` | results file, 6-decimal formatting, totals |
| `fnv.odin` | FNV-1a 64 |
| `langbench_test.odin` | unit tests; its `#+test` tag keeps it out of `odin build` |

## Odin-specific choices

- Floating point: Odin emits plain `fmul`/`fadd` with no fast-math or contraction flags unless the code asks for them
  (`intrinsics.fused_mul_add`, `#fast_math`-style intrinsics); nothing here does. Checked on the binaries:
  `otool -tv build/light/langbench | grep -ciE '\bf(n)?(madd|msub)\b'` gives 0, and 0 for `build/speed` too (whole binary,
  runtime included).
- Untyped constant expressions such as `(1.0 / 3.0) * 10000.0` are folded exactly at compile time (one rounding). The
  sources only combine run-time values, so every step is one rounded f64 operation; the slope test notes the trap.
- Threads: `core:thread`, one `^Job` shared by the workers; each takes the next unit with `sync.atomic_add` and owns one
  `Scratch`. `threads = 1` runs the same worker loop on the main thread.
- Formatting: `net_bps` uses Odin's native `u128` for the exact `m * 15625` shift-and-round of SPEC 8.4.
- Memory is not freed before exit (one-shot process); the tests use the temp allocator so the test runner's leak
  tracker stays quiet.
