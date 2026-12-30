# LangBench backtest in MoonBit

Implementation of `../SPEC.md` in MoonBit, native backend, standard library
(`moonbitlang/core`) only.

## Layout

| Path | Contents |
|---|---|
| `moon.mod` | module manifest |
| `*.mbt` (root package) | candle parsing, indicators, grid, simulation, number formatting |
| `*_test.mbt` | unit tests: parsing, indicators, formatting (SPEC 8.4 vectors) |
| `app/` | CLI, file IO, timing, worker threads (`threads.c`: small pthread bridge) |
| `cmd/none`, `cmd/light` | entry points; they differ only in the build label they print |

## Toolchain

moon 0.1.20261218, moonc v1.0.0-rc3, Apple clang 21 (arm64).

```sh
export MOON_HOME=$HOME/.local/moonbit
export PATH=$MOON_HOME/bin:$PATH
```

## Build

```sh
# none: no optimisation (moonc -O0, emits the object file directly)
moon build --target native --debug cmd/none
# light: release (moonc -> C, then cc -O2)
moon build --target native --release cmd/light
```

moon compiles every C file with `-ffp-contract=off` (no FMA contraction); no
fast-math is used. Both binaries were checked for fused multiply-add
instructions (`otool -tv <exe> | grep -E 'f(n)?m(add|sub)'`: none).

## Test

```sh
moon test --target native
moon fmt
```

## Run

```sh
_build/native/debug/build/cmd/none/none.exe     <data_dir> <out_file> <threads> [step]
_build/native/release/build/cmd/light/light.exe <data_dir> <out_file> <threads> [step]

# example, from the repository root
moonbit/_build/native/release/build/cmd/light/light.exe data out/moonbit-light-t10-step16.txt 10 16
cmp out/moonbit-light-t10-step16.txt expected/step16.txt
```

## Threads

`moonbitlang/core` has no OS threads, so `app/threads.c` wraps
`pthread_create`/`pthread_join`. MoonBit reference counts are not atomic, so
each worker receives its own deep copy of the candles and settings (made inside
`compute_s`) and returns a fresh result array that the main thread reads only
after `pthread_join`. Units are assigned round-robin; results are placed back
in unit order.
