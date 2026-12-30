---
name: zig-performance
description: Read before writing, building or optimising Zig code (0.17), including plugins (dynamic libraries).
---
# Zig in one page
## Build (tested: 0.17.1)
- Production: `zig build -Doptimize=safe` (ReleaseSafe: optimised, safety checks kept). Debug: `-Doptimize=debug`.
- `fast` (ReleaseFast) turns safety checks off; `small` targets size. The names `ReleaseSafe`/`Debug` are now `safe`/`debug`; `build-exe` takes `-O fast`.
- Binary runs on another Mac: add `-Dcpu=apple_m1` (or the oldest target). Default is the building machine's CPU.
## Mistakes an LLM makes (pre-0.17 code)
- `pub fn main(init: std.process.Init) !void` gives `init.gpa`, `init.io`, `init.minimal.args`; files and clocks go through `std.Io` (`std.Io.Dir`, `std.Io.Timestamp`; `std.time.Timer` is gone).
- `std.ArrayList` is unmanaged: `var l: std.ArrayList(T) = .empty; try l.append(gpa, x); l.deinit(gpa);`
- `a ** n` is removed: `@splat(0)`. `void{}`, `errdefer |err|` and `i0` are removed.
- `std.Thread.Mutex/Condition/WaitGroup` moved to `std.Io.Mutex/Condition/Group`; `std.Thread.Pool` is removed. `std.Thread.spawn` still works.
- `@Type` is replaced (`@Int`, `@Struct`...); `@cImport` is removed (translate C in `build.zig`, official `translate-c` package).
- `getLast()` is deprecated: `last().?`. `std.heap.stackFallback` is removed (`BufferFirstAllocator`).
- Real bug here: `@max(x, 1)` with a comptime bound narrowed the result to `u31`, then `integer overflow` panic. Annotate: `const e: i32 = @max(x, 1);`
## Speed
- Use `safe` first: 3.65 s on the Apple M1 backtest here, level with C `-O3` (3.62 s, other session).
- 0.17.0 keeps LLVM loop vectorisation disabled (miscompile workaround): write `@Vector` code where SIMD matters; do not expect auto-vectorised loops.
- `std.MultiArrayList` gives struct-of-arrays storage. Allocate scratch once per worker, not per unit.
- Threads: a `std.atomic.Value(usize)` counter hands out work; one result slot per unit.
- `@setFloatMode(.optimized)` and `@setRuntimeSafety(false)` are per-block; use only in a measured hot spot.
## Traps
- `+ - *` overflow is illegal behaviour (panic in `safe`/`debug`). Wrapping: `+% -% *%`; saturating: `+| -|`.
- Float mode is `strict` by default (no FMA fusion); `.optimized` changes results.
- Plugins: a panic kills the host; export with `export fn` and `extern struct` (plain structs have no layout guarantee).
- Plugins: with safety checks, macOS never unloads the library (thread-local in the panic handler). Build with `-fsingle-threaded` (then not thread-safe) to unload.
- Plugins: load a copy under a new name, or the old version keeps answering silently. `std.DynLib` reports every dlopen failure as `FileNotFound`; no Windows support.
## Check before saying done
```sh
zig fmt --check .
zig build test -Doptimize=debug --summary all
zig build test -Doptimize=safe --summary all
```
- Then run the real program in the production build and compare its output: here tests and runs, not the compiler, found the overflow.
## Sources
- zig/README.md, zig/build.zig, zig/src/, REPORT.md, RESULTS.md, RESULTS-DETAILS.md, plugins/zig/meta.json
- https://ziglang.org/documentation/0.17.1/
- https://ziglang.org/download/0.17.0/release-notes.html (and 0.16.0)
