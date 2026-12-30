---
name: sweat-performance
description: Use before writing, reviewing or speeding up Sweat (.swt) code.
---
# Sweat in one page
## Build (1.2.4)
- Production: `sweat build . --release -o bin/app`. Plain `sweat build` gives the identical binary: it already optimises.
- Debug: `--no-opt` turns optimisation off.
- Bounds and integer overflow checks stay on in `--release`.
- `sweat.json`: `"lints": {"unsafe": "forbid", "unused_must_use": "deny"}`.
## Mistakes an LLM makes (this is not Rust or Python)
- No `2.5e-7`: 1.2.4 gave E0008 "unknown numeric suffix" here; write the decimal.
- Generics `List[Int]`, not `<>`. Imports `use std.rt (to_f64)`, not braces. Indent two spaces.
- Match arms `0 { "zero" }`, no `=>`. Variants `.some(v)`, `.none`; `Option.none` without parentheses.
- Structs: `Point(x: 1, y: 2)`. Locals: `let` immutable, mutable `var x = 0` or `x := 0` (not `var x := 0`).
- Mutable arguments need `inout` at declaration AND call site.
- Casts are functions from `std.rt` (`to_int`, `to_usize`, `to_f64`); suffix literals `1usize`.
- Effects in this order: `unsafe async io fails E`. Propagate with `?`, or `expr else fallback`.
- `String` is not iterable (E0601): use `s.byte_at(i)`. Length is `#s`.
- Growable list: `var xs: List[Int] = List.empty()` then `xs.push(1)`; without a type, `[1, 2]` is a fixed array.
- `loop`/`while`/`unsafe` inside a call argument is E0220: bind to a local first.
- Unused `Result`/`Option`/value is an error: `let _ = expr`.
## Speed
- Move hot inner loops (window sums, max, min) into small functions: 18.7 to 16.0 s here (Apple M5, load not controlled).
- Reuse preallocated lists (`List.filled`, `List.with_capacity`) passed as `inout`.
- `--fast-math`: about 1% (24.71 to 24.38 s, Apple M1) and changes float results: not worth it.
- `--pgo` does not work on macOS.
- `simd for` / `par for` only for independent iterations into a distinct fixed array; reductions are E0661.
- Profile with `sweat profile`; read code with `sweat asm --fn NAME --release`.
- Expect about 7x C on this scalar float loop (Apple M1); publisher kernel claims did not all reproduce.
## Traps
- Overflow traps: `wrapping_add/sub/mul` from `std.rt` for hashes; `checked_*` from `std.math` for untrusted sizes.
- Benchmarks: a pure kernel repeated with the same arguments was computed once here; change an input each pass.
- No fused multiply-add without `--fast-math`.
- 58 documented std names do not import on macOS (in `proc`, `sandbox`, `fs`, `os`, `rt`, `time`, `io`; mostly Linux functions): build on the target.
- A `sweat test` failed here because its synthetic prices gave no trade: make test data exercise the code.
- Plugins on macOS: no native dylib (`--dylib` refused, `--shared` panics). Tested workaround: build for ios-arm64, `vtool`, `codesign`.
- Plugins: only scalars and raw pointers cross; `DynLib.sym` signature is unchecked; keep mutable state on one thread.
- Plugins: a panic or bad access kills the host; isolate untrusted code in a child process.
## Check before saying done
```sh
sweat fmt . --check && sweat lint . && sweat test . && sweat build . --release -o bin/app
```
- `sweat explain E0801` for any code; `sweat fix --plan` before applying. Compare real output with the expected one.
## Sources
- `sweat/`, `plugins/sweat/`, `REPORT.md`, `RESULTS-DETAILS.md`
- https://github.com/taserob/sweat-lang/blob/v1.2.4/docs/agent/llms.txt , .../docs/CHECKED_MATH.md , .../SPEC.md , .../docs/IOS.md
- `sweat --help` (1.2.4)
