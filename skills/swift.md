---
name: swift-performance
description: Read before writing, building or optimising Swift 6 (SwiftPM or swiftc, macOS).
---
# Swift in one page

## Build (tested: Apple Swift 6.4.2, arm64)
- Production: `swift build -c release` (`-O`, whole module). Bounds and overflow checks stay on.
- Debug: `swift build -c debug` (`-Onone`). Never time it: 539 s against 3.585 s in release (1 thread, Apple M1).
- Plain `swiftc`: pass `-O`; add `-whole-module-optimization` for several files.
- `-Ounchecked` removes safety checks: 3.515 to 3.373 s (M1, 4%). Do not use it unasked.

## Mistakes an LLM makes
- Mutable global or `static var` in Swift 6 mode: compile error. Use `let`, an actor or global actor; `nonisolated(unsafe)` only with your own synchronisation.
- Passing non-`Sendable` values across tasks or threads: make the type `Sendable` or keep it in one isolation domain.
- `Atomic` (`import Synchronization`) and `UInt128` need `platforms: [.macOS(.v15)]`.
- Expecting `+ - *` to wrap: they trap. Wrapping is `&+ &- &*` (hashes).
- Exporting to C: `@c` needs Swift 6.3+ and only C-representable types (no `String`, `Array`, Swift struct).

## Speed
- Value types in arrays; reuse buffers passed `inout`, one set per worker. `var b = a; b.append(x)` copies.
- Classes: mark `final` or `private` to get direct calls.
- Keep generic code and its callers in one module (specialisation).
- `withUnsafeMutableBufferPointer` to give threads disjoint result slots.
- Threads for CPU work: `Thread` + `DispatchGroup`, index from `Atomic<Int>.wrappingAdd(1, ordering: .relaxed).oldValue`.
- Measured, no gain (M1): `-enforce-exclusivity=unchecked`, `-cross-module-optimization`; full LTO was 2% slower.

## Traps
- No automatic fused multiply-add; `addingProduct` requests one.
- Index out of range and overflow are traps, not catchable errors: the process ends.
- An unsafe buffer pointer is valid only inside its closure: wait for all workers before leaving it.

## Plugins (tested here)
- A dylib built with default options is never unloaded: every new version stays in memory (1,010 loads: 75 MB). Renaming `__objc_imageinfo` is not a safe cure.
- Load a private copy: overwriting a still-mapped plugin with `cp` got the host killed.
- Unique module name per plugin and version, or class names collide.
- Catching a plugin's thrown error needs a shared protocol library (add `-enable-library-evolution` if it changes without rebuilding plugins).
- A trap or bad access in a plugin kills the host: run untrusted or fragile plugins in a child process.

## Check before saying done
```sh
swift build -c release && swift test
swift format lint --strict -r Package.swift Sources Tests
cmp out.txt expected.txt    # after 1-thread and N-thread runs
```

## Sources
- `swift/README.md`, `swift/Package.swift`, `swift/Sources/`, `RESULTS.md`, `RESULTS-DETAILS.md`, `plugins/swift/`
- https://github.com/swiftlang/swift/blob/main/docs/OptimizationTips.rst
- https://github.com/swiftlang/swift-migration-guide/blob/main/Guide.docc/CommonProblems.md
