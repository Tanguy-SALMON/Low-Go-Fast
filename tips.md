# Tips & tricks

Optimisation and hot reload advice taken from the notes, skills and results of this repository. Times are compute seconds on an Apple M1, 1 thread unless stated; they come from different sessions, so compare small gaps with care.

## Optimisation: every language

What held across this backtest.

- **Build the production setting** before judging: without optimisation V is **13x slower**, Odin's default **9x slower**, and Swift debug takes 539 s.
- **Check the default**: Odin, V, C and Blood need a flag; Go and Sweat already optimise by default.
- **Read the project's config** first: it can lower the level (Nim here: clang -O1, 6.23 s; -O3, 4.42 s).
- **Profile first**, then tune the hot spot.
- **Allocate scratch buffers once per worker**; nothing allocated in the unit loop.
- **One flat array per field** (all closes together) for column scans.
- **One result slot per unit** and an atomic counter to hand out work: no lock on results.
- **Use all cores**: 8 threads gave about **5x** for compiled languages on the M1 (4 fast + 4 slow cores).
- **Safety checks**: removing them gained about 4% in Swift and Odin and under 1% in Go; keep them.
- **Exact floats**: clang, Go and OCaml on arm64 may **fuse a*b+c**; the fix differs per language, verify with `otool -tv`. Fast-math changes results.
- **Compare the output** with the expected one after every optimisation.
- **Time it fairly**: one process at a time, a **C control** in the same session, one untimed first launch (macOS checks a new binary).

## Plugins and hot reload: every language

Rules for the program that loads the plugins. Memory and load-time details are from an Apple M5.

- **Wait until a file stops changing** before loading it; deliver files by **rename**, not by `cp` onto a loaded one (a host was killed that way with Swift).
- **Load a private copy under a new name** for native libraries: the same path can silently answer with the **old code**.
- **dlclose is not unload**: on macOS a library with **thread-local variables** stays mapped (Swift libraries stay for another reason). Measure memory over many reloads.
- **Do not trust file dates alone**: whole-second times can miss a same-size rewrite; compare a content hash (seen in Elixir, Kujo, Python).
- **Nothing checks a native signature** after dlsym: version the contract yourself and validate returned values.
- **Finish work in progress** before removing a plugin, and keep its history.
- **Decide** what happens to files already in the folder at first start, and to changed content under the same name if settings must stay frozen.
- **Untrusted or fragile code goes in a child process**: catching errors is not surviving a bad memory access, and it is not a sandbox.
- **Expect a first-load check**: a fresh copy cost about 44 to 47 ms on the M5.
- **Feature by feature**: see the [plugin matrix](plugins.html).

## Blood

[Blood skill: one page](skills/blood.md)

- **Speed**: Build with **--opt 3** (4.46 to 4.11 s); keep hot running values in **plain f64 locals**, not a struct.
- **Speed**: **Borrow, do not clone** (`get_view`); merge passes over the same column. `std.simd` took a rewrite to 1.19 s (3.15 s without).
- **Plugins**: Exports are non-generic, no `fails`; after a trap check `blood_last_trap_code()` on the same thread.
- **Plugins**: **Never unmapped** on macOS: load each version under a new file name.

## C

[C skill: one page](skills/c.md)

- **Speed**: **-O3** (3.62 s against 3.79 s at -O1) with **-ffp-contract=off** when bits must match.
- **Speed**: No bounds or overflow checks: run **ASan+UBSan**, and TSan for threads.
- **Plugins**: **Real unload** with dlclose, once the last reference is gone.
- **Plugins**: A crash in a plugin **kills the host**.

## Elixir

[Elixir skill: one page](skills/elixir.md)

- **Speed**: Build a tuple once for **O(1) reads** (`elem/2`); prepend to lists and reverse once.
- **Speed**: **Task.async_stream** with `timeout:` for long work; share read-only data with `:persistent_term`, written once.
- **Plugins**: One module per name; only **current + old** versions, and purge kills processes still in old code.
- **Plugins**: No sandbox; run risky code in an unlinked or separate VM.

## Gleam

[Gleam skill: one page](skills/gleam.md)

- **Speed**: Hot loops in **tail form** with an accumulator; O(1) reads through an Erlang tuple.
- **Speed**: One process per slice of work; large read-only data in `persistent_term`.
- **Plugins**: Each plugin needs its **own module name and build**; its imports must already be in the host.
- **Plugins**: **Validate returned values**: loaded types are not checked.

## Go

[Go skill: one page](skills/go.md)

- **Speed**: `go build` is the production build; `-B`, Go 1.26 and PGO each gave **under 1%** or nothing here.
- **Speed**: Find heap escapes with `-gcflags=-m=3`; write `float64(x*y) + z` to **stop FMA**.
- **Plugins**: **Never unloaded** (about 350 KB per new build); same Go version and flags as the host.
- **Plugins**: `recover` covers **its own goroutine only**; 1.23.6 on macOS 27 needs `-ldflags=-w`.

## Grace

- **Speed**: `grace build --release` (10.49 s; the default `grace build`: 12.19 s).
- **Exact floats**: `--release` fuses a*b+c with no switch; pass products through `hint.black_box`.
- **Safety**: signed overflow traps are off by default; `--checked-arith` turns them on.
- **Plugins**: not tested.

[Grace skill: one page](skills/grace.md)

## Kujo

[Kujo skill: one page](skills/kujo.md)

- **Speed**: **Bundle into one file**: 3399 to 922 s. Declare `mut` once before a hot loop and assign inside.
- **Speed**: **spawn_task** runs on several cores; `--auto-jit` gave nothing, `--jit` crashed.
- **Plugins**: `import` takes a written name, not a path; it re-runs only if file size or whole-second date changed.
- **Plugins**: Unloads properly; `exit()` in a plugin ends the host.

## Common Lisp

[Common Lisp skill: one page](skills/lisp.md)

- **Speed**: Keep **(safety 1)**; speed 3 gave no gain over speed 1 here. **Declare types** and use specialised `double-float` arrays.
- **Speed**: Read the compiler efficiency notes; profile with `sb-sprof`.
- **Plugins**: A `.fasl` loads only in the **exact SBCL version**; one package per plugin.
- **Plugins**: Catch **serious-condition**, not only `error`; do not load in parallel.

## MoonBit

[MoonBit skill: one page](skills/moonbit.md)

- **Speed**: `moon build --release` (debug: 17.06 s against 4.09 s); **FixedArray[Double]** for numeric buffers.
- **Speed**: No threads in core: a C file, and a **deep copy per thread**.
- **Plugins**: Build with **MOONBIT_ALLOCATOR=system** or the library never unloads.
- **Plugins**: Call `moonbit_init` first; a panic **kills the host**.

## Nim

[Nim skill: one page](skills/nim.md)

- **Speed**: `-d:release` with clang **-O3** (4.42 s against 6.23 s at -O1); `-d:danger` turns all checks off.
- **Speed**: Pass `openArray`, use `sink` / `lent` to avoid copies.
- **Plugins**: Build host and plugin with **-d:useNimRtl**, link with **-dead_strip**.
- **Plugins**: Call `NimDestroyGlobals` before unload; a `{.threadvar.}` keeps the library loaded.

## Objective-C

[Objective-C skill: one page](skills/objc.md)

- **Speed**: **-O3** (3.37 s against 3.645 s at -O1); hot loops as **plain C** over `double *`.
- **Speed**: No message send or `NSNumber` in numeric loops; `@autoreleasepool` per thread body.
- **Plugins**: Link with **-bundle**, not -dynamiclib, to unload; **release every plugin object** first.
- **Plugins**: Class names are process-wide: make each unique.

## OCaml

[OCaml skill: one page](skills/ocaml.md)

- **Speed**: **float array** is unboxed; annotate types on hot comparisons.
- **Speed**: `-O3` is ignored without flambda; bind each product with `let` to avoid `fmadd`.
- **Plugins**: **Never unloaded**; copy to a unique name and use `loadfile_private`.
- **Plugins**: Link the host with `-linkall`; `allow_only` is **not a sandbox** in native code.

## Odin

[Odin skill: one page](skills/odin.md)

- **Speed**: Always **-o:speed** (3.53 s; default `-o:minimal`: 32.16 s).
- **Speed**: Remove bounds checks only in a proven hot block with `#no_bounds_check`.
- **Plugins**: **-no-thread-local** allows unload (plugin then effectively single-threaded); otherwise load a copy under a new name.
- **Plugins**: A failed check **stops the host**.

## Python

[Python skill: one page](skills/python.md)

- **Speed**: **Processes, not threads**, for CPU work with the GIL (8 threads: 186.57 s against 185.94 s).
- **Speed**: Hot code in a function with local variables; prefer built-ins written in C.
- **Plugins**: Set **sys.dont_write_bytecode**; register as `plugin_<name>`; `gc.collect()` after unload.
- **Plugins**: `importlib.reload` needs a lock; old references keep old code.

## Rust

[Rust skill: one page](skills/rust.md)

- **Speed**: **opt-level 3**, not 1 (3.475 s against 3.933 s); release overflow checks are **off** unless enabled.
- **Speed**: `incremental = true`: same run speed, one-line rebuild 0.86 to 0.31 s.
- **Plugins**: A plugin that carries **std is never unloaded**: load a private copy.
- **Plugins**: Each plugin must **catch_unwind** its own panics.

## Sweat

[Sweat skill: one page](skills/sweat.md)

- **Speed**: **Move hot inner loops into small functions** (18.7 to 16.0 s on an M5, load not controlled).
- **Speed**: `--fast-math` gains about 1% and changes results; `--pgo` does not work on macOS.
- **Plugins**: No native dylib on macOS: tested workaround is an **iOS build, vtool, codesign**.
- **Plugins**: Real unload; a panic or bad access **kills the host**.

## Swift

[Swift skill: one page](skills/swift.md)

- **Speed**: `swift build -c release`; never time debug. **Value types** and `inout` buffers.
- **Speed**: Exclusivity off and cross-module gave nothing; full LTO was 2% slower.
- **Plugins**: **Never unloaded** by default (1,010 loads: 75 MB); do not rely on renaming `__objc_imageinfo`.
- **Plugins**: Unique module name per plugin and version; overwrite by rename or load a private copy.

## TypeScript

[TypeScript skill: one page](skills/typescript.md)

- **Speed**: **Float64Array** reused per worker; no `BigInt` in hot loops.
- **Speed**: CPU work in **worker_threads** with `SharedArrayBuffer`.
- **Plugins**: `import()` **cannot unload**: add `?v=N` to get new code (about 4 KB kept per reload of a tiny module).
- **Plugins**: `.cts` with `require()` and cache delete does free it.

## V

[V skill: one page](skills/v.md)

- **Speed**: Ship **-prod** (61.59 s without); on release 0.5.3 add `-nocache` (4.74 s against 17.35 s).
- **Speed**: Preallocate scratch; **reuse workers**, each ended thread keeps about 16 KB on macOS.
- **Plugins**: **Never unloaded** on macOS: the host aborts at the **255th load** (509th with `-gc none`).
- **Plugins**: A panic ends the host; export with `@[export]`.

## Zig

[Zig skill: one page](skills/zig.md)

- **Speed**: **-Doptimize=safe** (3.65 s); add `-Dcpu=apple_m1` to run on another Mac.
- **Speed**: 0.17.0 keeps loop vectorisation off: write **@Vector** where SIMD matters.
- **Plugins**: **-fsingle-threaded** allows unload with safety checks (plugin then not thread-safe).
- **Plugins**: Load a copy under a new name; a panic **kills the host**.
