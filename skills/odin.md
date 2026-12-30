---
name: odin-performance
description: Read before writing, building or optimising Odin code, including plugins (dynamic libraries).
---
# Odin in one page
## Build (tested: dev-2026-12a)
- Production: `odin build src -o:speed -out:app` (bounds checks kept).
- The default is `-o:minimal`, barely optimised: never ship or benchmark it. Debug: `-debug` (implies `-o:none`).
- `-o:aggressive` ("use with caution"), `-no-bounds-check`, `-disable-assert`, `-no-type-assert` remove or risk safety; `-microarch:native` ties the binary to this CPU.
- The output folder must exist (`mkdir -p` first).
## Mistakes an LLM makes
- No methods, no exceptions, no capturing closures (lambdas are non-capturing). Pass state as arguments: `thread.create_and_start_with_poly_data(&job, worker)`, then `thread.join`, `thread.destroy`.
- File API takes an allocator and returns an error, not a bool:
```odin
data, err := os.read_entire_file(path, context.allocator)
if err != nil { os.exit(1) }
```
- `os.write_entire_file(path, text)` also returns an error; list a folder with `os.read_all_directory_by_path(dir, allocator)`.
- No implicit numeric conversions: write `f64(n)`.
- dev-2026-12a breaking: `core:flags` Unix style needs `--long`; `png.save` and Deflate procs gained a parameter before `allocator` (pass `allocator` by name); rebuild code made by older compilers.
## Speed
- Apple M1 backtest here: `-o:speed` 3.53 s, `-o:minimal` 32.16 s (9x). `-o:aggressive` 3.49 s, `+ -no-bounds-check` 3.40 s: small gains, keep checks.
- `-microarch:apple-m1` gave no gain here.
- Remove checks only in a proven hot block with `#no_bounds_check { }`, not program-wide.
- `#soa` arrays for field-wise loops; `#unroll(N)`; `core:simd` for explicit vectors.
- Threads: `sync.atomic_add(&job.next, 1)` hands out work; one scratch set per worker.
- `-lto:thin` needs `lld` (did not link on macOS without it).
## Traps
- Signed integer overflow wraps silently: no panic. Check sizes yourself (`base:intrinsics` has `overflow_add`, `saturating_add`).
- `defer` runs at end of scope, not end of procedure (unlike Go).
- `x: int = ---` is uninitialised memory.
- Slices, dynamic arrays and maps are references; fixed arrays are values. Free with `delete`, temporaries in `context.temp_allocator`.
- Untyped constant expressions are folded exactly (one rounding); step-by-step float results need run-time values.
- Floats are not fused unless you ask (`intrinsics.fused_mul_add`).
- Plugins: `-build-mode:dll`, `@(export)` + `proc "c"`; a `"c"` proc gets no `context`, set one before using allocators or logging.
- Plugins: a failed check stops the host. With default options the library is never unloaded and the old version keeps answering: load a copy under a new name; `-no-thread-local` allows unload (plugin then effectively single-threaded).
- `dynlib.symbol_address` returns an untyped pointer: nothing checks the signature.
## Check before saying done
```sh
odin build src -vet -o:speed -out:app
odin test src
```
- Tests in a file tagged `#+test` stay out of `odin build`. `-sanitize:address|thread` for memory and race bugs.
## Sources
- odin/README.md, odin/src/, RESULTS-DETAILS.md (Odin), language.html (CHAIN), plugins/odin/meta.json, make.sh
- `odin help build`; https://odin-lang.org/docs/overview/ , https://odin-lang.org/docs/faq/
- https://github.com/odin-lang/Odin/releases/tag/dev-2026-12a , https://pkg.odin-lang.org/core/dynlib/
