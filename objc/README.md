# LangBench backtest, Objective-C

The backtest of [`../SPEC.md`](../SPEC.md): 2,304 settings on 7 symbols, every indicator recomputed for every unit.
Foundation and the C library only.

## Requirements

Xcode (`clang`, plus XCTest and `clang-format`, which `xcrun` finds). Checked with Apple clang 21.0.0 on arm64.

## Build

```bash
make none     # -O0  -> build/none/langbench
make light    # -O1  -> build/light/langbench
```

Both add `-std=c17 -fobjc-arc -fmodules -ffp-contract=off`, the warning set of the `Makefile` and `-Werror`.
`-ffp-contract=off` is required: clang fuses `a * b + c` by default on arm64, which changes the last bits of the results.

## Test and check

```bash
make test           # XCTest: parsing, formatting, indicators, simulation, threads
make analyze        # clang static analyzer
make sanitize       # build/sanitize/langbench, address and undefined-behaviour sanitizers
make format         # clang-format (.clang-format); `make format-check` only reports
```

## Run

```bash
build/light/langbench <data_dir> <out_file> <threads> [step]

build/light/langbench ../data ../out/objc-light.txt 10 16
cmp ../out/objc-light.txt ../expected/step16.txt
```

Exit codes: 0 done, 1 a file or candle error (message on stderr), 2 wrong arguments.

## Layout

| Path | Content |
|---|---|
| `CLI/main.m` | arguments, timing, summary |
| `Sources/LBCandleSeries` | candle file loading and exact decimal parsing |
| `Sources/LBIndicators` | EMA, ATR, RSI, slope, channel (C functions) |
| `Sources/LBSetting` | the settings grid |
| `Sources/LBSimulator` | one unit: indicators, then the simulation; owns the scratch arrays of a worker |
| `Sources/LBBacktest` | unit order, worker threads, totals, results file |
| `Sources/LBFormat`, `LBError` | hash and number formatting; error domain |
| `Tests/` | XCTest cases |

## Design notes

- The numeric loops are C functions over `double *`; classes own the memory (`NSMutableData`, released by ARC).
- `threads = 1` runs on the main thread. Otherwise `NSThread` workers take units from an atomic counter, each writes
  its results into its own slots, and a dispatch group waits for them. No more workers than units are started.
- `%.6f` is used for `net_bps`: the macOS conversion rounds the exact binary value half to even. The tests check the
  vectors of the specification and 10,000 exact ties.
- A data directory without any `.csv` file is an error.

## Documentation

- [Programming with Objective-C](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/ProgrammingWithObjectiveC/Introduction/Introduction.html)
  and its [error handling chapter](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/ProgrammingWithObjectiveC/ErrorHandling/ErrorHandling.html)
- [Foundation](https://developer.apple.com/documentation/foundation), [Thread](https://developer.apple.com/documentation/foundation/thread),
  [DispatchGroup](https://developer.apple.com/documentation/dispatch/dispatchgroup), [XCTest](https://developer.apple.com/documentation/xctest)
- [Automatic Reference Counting](https://clang.llvm.org/docs/AutomaticReferenceCounting.html),
  [clang user's manual](https://clang.llvm.org/docs/UsersManual.html) (`-ffp-contract`),
  [clang-format options](https://clang.llvm.org/docs/ClangFormatStyleOptions.html)
