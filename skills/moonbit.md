---
name: moonbit-performance
description: Read before writing any MoonBit code (young language: current syntax, native build, FFI, threads).
---
# MoonBit in one page
## Build (tested: moonc v1.0.0-rc3, moon 0.1.20261218, Apple clang 21, arm64)
- Production: `moon build --target native --release cmd/main` (moonc to C, then `cc -O2 -ffp-contract=off`).
- Debug: `moon build --target native --debug cmd/main`; 4x slower here (17.06 s vs 4.09 s, M1). Never benchmark it.
- A panic (out-of-bounds, `abort`) ends the process in any build.

## Mistakes an LLM makes (26 errors, 51 warnings for one agent here)
- `try?` has been removed (compile error): use `expr catch { e => ... }` or `try ... catch ... noraise`; return `Err` yourself for a `Result`.
- `#cfg(debug)` does not exist. `#cfg` takes `true`, `false`, `target=`, `platform=`, `not`, `all`, `any`. For two build labels, use two entry packages.
- Entry package needs `fn main` (or `async fn main`) and `pkgtype(kind: "executable")` in `moon.pkg`.
- Manifests are `moon.mod` and `moon.pkg`; get the package layout building before writing the code.
- FFI needs `extern "C" fn name(...) -> T = "c_symbol"`, `#external type` for handles, `#owned`/`#borrow` annotations, and `"native-stub": [ "x.c" ]` in `moon.pkg` options.
- Unsuffixed integers are `Int` (32-bit); `1L`, `1UL` for 64-bit. No implicit conversion: `n.to_double()`.
- Loops: `for i in 0..<n`, `0..<=n`; mutable locals need `let mut`.
- Read compiler warnings: most here were deprecated syntax. Do not copy pre-1.0 examples.

## Speed
- `FixedArray[Double]` for fixed-size numeric buffers (`Array` grows); allocate scratch once per worker.
- `FixedArray::make(n, obj)` shares one object in every cell: use `FixedArray::makei`.
- Build strings with `StringBuilder`.
- Profile: `moon run --target native --release --profile cmd/main` (macOS uses `xctrace`).
- Release build reached 1.07x C here on a float loop (4.09 s vs 3.84 s, M1).

## Traps
- No OS threads in `moonbitlang/core`: threads need a C file (pthread).
- Reference counts are not atomic: give each thread its own deep copy, read its result only after join. Copies cost memory (163 MB at 8 threads).
- Keep `-ffp-contract=off` for any C you compile yourself; check with `otool -tv exe | grep -E 'f(n)?m(add|sub)'`.
- Plugins: moon builds only a static library; link it with `cc -dynamiclib`, call `moonbit_init` first.
- macOS: build plugins with `MOONBIT_ALLOCATOR=system`, or they never unload and the old version keeps answering.
- Only numbers, `FixedArray`, `Bytes`, `Ref` and a few others have a stable C form; no structs or closures across.
- Top-level values are not freed at unload. A plugin panic kills the host. No sandbox for native code.

## Check before saying done
```sh
moon fmt
moon test --target native
moon build --target native --release --deny-warn
```

## Sources
- moonbit/README.md, moonbit/app/, plugins/moonbit/{meta,result}.json, REPORT.md, RESULTS.md, RESULTS-DETAILS.md
- https://docs.moonbitlang.com/en/latest/language/fundamentals.html , .../language/error-handling.html , .../language/ffi.html
- Downloaded copies: .../language/attributes (cfg), release note 2026-06-08 (0.10.0: `try?` deprecated, `--profile`)
