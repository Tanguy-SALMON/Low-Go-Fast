# LangBench in Swift

The backtest of [`../SPEC.md`](../SPEC.md) in Swift 6: a SwiftPM package that uses only the standard library, Foundation and
Synchronization, all shipped with the toolchain. Needs macOS 15 or later and Swift 6.

## Build

| Label | Command | Optimisation | Binary |
|---|---|---|---|
| `none` | `swift build -c debug` | `-Onone` | `.build/debug/langbench` |
| `light` | `swift build -c release` | `-O` (whole module) | `.build/release/langbench` |

`-O` is the lowest optimised speed level Swift has. `-Ounchecked` is not used: overflow and bounds checks stay on in both builds.

## Test, format, run

```bash
swift test
swift format lint --strict -r Package.swift Sources Tests
.build/release/langbench ../data ../out/swift-light-t10-s16.txt 10 16   # <data_dir> <out_file> <threads> [step]
cmp ../out/swift-light-t10-s16.txt ../expected/step16.txt
```

Exit codes: 0 success, 1 load or write error, 2 wrong command line.

## Layout

- `Sources/LangBenchCore/`: the logic.
  - `Arguments`, `BenchError`: command line and errors.
  - `Candles`, `NumberParsing`: strict CSV loading and exact decimal parsing.
  - `Setting`: the grid. `Indicators`: section 4. `Simulation`: section 5. `Backtest`: units and threads.
  - `Fnv1a`, `NumberFormatting`, `Report`: hash and output.
- `Sources/langbench/`: the executable (timing, stdout, exit codes).
- `Tests/LangBenchCoreTests/`: Swift Testing suites.

## Notes

- **No caching.** Every unit recomputes every indicator; only the scratch arrays are reused, one set per worker.
- **Threads.** `1` runs on the main thread. `N` starts N `Thread`s that take units from an atomic counter.
- **Floating point.** The compiler does not fuse `a * b + c`; a fused operation has to be requested with `addingProduct`. To
  check a binary, this must print 0:
  `objdump -d .build/release/langbench | grep -cE 'fn?m(add|sub)|fml[as]'`
- **`none` is very slow.** Without optimisation, `Array` subscripts and `for i in a..<b` go through unspecialised generic code.

## Documentation

- The Swift Programming Language: <https://docs.swift.org/swift-book/>
- Standard library: <https://developer.apple.com/documentation/swift>
