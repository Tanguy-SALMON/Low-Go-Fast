# LangBench backtest in C

C17 implementation of [`../SPEC.md`](../SPEC.md): 2,304 settings x 7 symbols, every indicator recomputed for every unit.
C standard library and POSIX only (`pthread`, `dirent`, `stat`, `clock_gettime`): macOS has no `<threads.h>`.

## Build, test, run

Needs `clang` and `make`. Run from this folder.

```bash
make                # both builds, no warnings expected
make test           # unit tests in both builds
make verify         # step 16, 1 and 10 threads, both builds, cmp with ../expected/step16.txt
make verify-full    # step 1, 10 threads, light build, cmp with ../expected/step1.txt
make format         # clang-format (from PATH or Xcode); `make format-check` only checks
make clean

build/light/langbench <data_dir> <out_file> <threads> [step]
build/light/langbench ../data ../out/c-light-step16-t10.txt 10 16
```

Exit codes: 0 success, 1 runtime error (bad data, I/O, memory), 2 usage error.

| Build | Binary | Optimisation |
|---|---|---|
| `none` | `build/none/langbench` | `-O0` |
| `light` | `build/light/langbench` | `-O1` |

Flags of both builds: `-std=c17 -ffp-contract=off -pthread` plus the warnings listed in the `Makefile`.

## Layout

| Files | Content |
|---|---|
| `src/candles.c` | exact decimal parser, candle files, data folder (SPEC 3) |
| `src/indicators.c` | EMA, ATR, RSI, regression slope, channel (SPEC 4) |
| `src/simulate.c` | exits, trades, signals (SPEC 5) |
| `src/grid.c` | the settings in `sid` order (SPEC 6) |
| `src/runner.c` | units on the main thread or on workers (SPEC 7) |
| `src/report.c`, `include/hash.h` | 6-decimal formatting, results file, totals, FNV-1a (SPEC 8) |
| `src/cli.c`, `src/main.c`, `src/error.c` | arguments, timing and summary, error text |
| `tests/` | unit tests; `tests/fixtures/` are made-up lines for the loader test, not market data |

## Design notes

- **Floating point.** Clang fuses `a * b + c` inside an expression by default. `-ffp-contract=off` forbids it, the
  `FP_CONTRACT OFF` pragma repeats it in the numeric files, and each formula step is its own statement.
- **Errors.** A failing function returns `false` with a message in `struct error`; only `main` prints.
- **Threads.** Workers take the next unit from an atomic counter and write to that unit's own slot. Each worker owns its
  scratch arrays, allocated once. No indicator is cached between units.
- **`net_bps`.** Integer method of SPEC 8.4 with `unsigned __int128`, a clang/gcc extension.

## Documentation

- C language: <https://en.cppreference.com/w/c/language>
- C standard library: <https://en.cppreference.com/w/c>
- `FP_CONTRACT`: <https://en.cppreference.com/w/c/preprocessor/impl>
- Atomic operations: <https://en.cppreference.com/w/c/atomic>
- Fixed-width integers and `PRI` macros: <https://en.cppreference.com/w/c/types/integer>
- POSIX functions: the installed manual pages (`man pthread_create`, `man scandir`, `man clock_gettime`)
