---
name: gleam-performance
description: Read before writing or optimising Gleam code on the Erlang target.
---
# Gleam in one page
## Build (tested: Gleam 1.19.2, Erlang/OTP 29.2.1)
- Production: `gleam export erlang-shipment`, then `build/erlang-shipment/entrypoint.sh run args` (`erl` on PATH).
- Dev: `gleam build`, `gleam run -- args`
- No optimisation levels and no float flags: both produce the same BEAM bytecode. Do not invent `--release`.
- Targets: `erlang`, `javascript` only (no wasm).

## Mistakes an LLM makes
- `list.range` no longer exists: use `int.range(from:, to:, with:, run:)` (a fold; `to` is excluded, as in `gleam/src/langbench.gleam`) or recurse.
- `gleam/list` has no `at`: no indexed access on lists.
- Do not assume an old test library still exists: check the current dependency; plain `assert` + `main` works.
- Float operators differ: `+. -. *. /. <. <=. >. >=.`; no implicit Int/Float conversion (`int.to_float`).
- No `if`, `return`, loops, `null`, exceptions: `case` (guards with `if`), recursion, `Result`, `use` with `result.try`.
- `@external` FFI is unchecked: declare the real return type. `file:write_file` returns the atom `ok`, not `Ok(Nil)`; matching it wrongly crashed a run after writing a correct file.
- Libraries: no `panic` / `let assert` for fallible cases; return `Result`.

## Speed
- Tail calls are optimised: put hot loops in tail form with an accumulator.
- Lists are linked: prepend then `list.reverse` once; never append in a loop.
- O(1) reads: an Erlang tuple behind an opaque type with `@external(erlang, "erlang", "element")` (1-based) and `list_to_tuple`; see `gleam/src/langbench/array.gleam`.
- Build output as `StringTree`, write once.
- Parallelism: one process per contiguous slice of work (`erpc:send_request` on the local node, or a process library); collect in order.
- Messages and closures sent to processes are copied; share large read-only data with `persistent_term`, written once.
- Measured (Apple M1): shipment 86.9 s at 1 thread, 20.0 s at 8; 24.6x the reference in RESULTS.md. Pick it for the VM, not for float arithmetic.

## Traps
- Division by zero returns zero (Int and `/.`): check divisors yourself; `int.divide` / `float.divide` return a `Result`.
- On the Erlang target a float overflow raises; there is no Infinity or NaN.
- Int is arbitrary precision on Erlang (no wraparound: mask for 64-bit hashes); on the JavaScript target it is a JS number, inexact beyond 2^53.
- `persistent_term` updates are expensive (global GC): write once.
- Plugins: module name comes from the source path (`src/plugin/alpha.gleam` is `plugin@alpha`); each needs its own name and build.
- Plugins: the loaded module's types are not checked: validate returned values. Its imports must already be in the host, else `undef`.
- Gleam with `gleam_stdlib` alone cannot catch a panic or receive a raw message: the host uses a small Erlang FFI file (`plugins/gleam/host_ffi.erl`).
- Plugins: no sandbox; old-version purge kills processes running it; new names create atoms that are never freed.

## Check before saying done
```sh
gleam format --check src test
gleam build --warnings-as-errors && gleam test
gleam export erlang-shipment
```
- Run the shipment (not only `gleam run`) and `cmp` output with the expected file.

## Sources
- gleam/README.md, gleam/src, gleam/gleam.toml, plugins/gleam/{meta,result}.json, plugins/gleam/host_ffi.erl, REPORT.md, RESULTS.md
- https://tour.gleam.run/everything/ , https://gleam-stdlib.hexdocs.pm/gleam/list.html
- https://gleam.run/frequently-asked-questions/ , https://gleam.run/documentation/conventions-patterns-and-anti-patterns/
- https://www.erlang.org/doc/system/data_types.html , /system/listhandling.html , /apps/erts/persistent_term.html
