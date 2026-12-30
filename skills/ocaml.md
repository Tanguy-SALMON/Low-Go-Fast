---
name: ocaml-performance
description: Read before writing or optimising native OCaml code (dune, floats, domains, Dynlink).
---
# OCaml in one page
## Build (tested: OCaml 5.5.2 without flambda, dune 3.25.0, arm64 macOS)
- Production: `dune build --profile release`. Bounds checks and `Division_by_zero` kept.
- Debug: `dune build` (dev profile). Run speed was the same here: 9.93 s dev, 10.00 s release (M1).
- `-O3`, `-inline` act only on a flambda compiler; otherwise silently ignored. Check the switch before adding them.
- `-unsafe` removes bounds and zero-divisor checks: out-of-range access is then undefined. Do not add it by default.

## Mistakes an LLM makes
- Float operators are `+. -. *. /.`; no implicit int/float conversion (`Float.of_int`, `Float.abs`).
- Array access `a.(i)`, assignment `a.(i) <- v`; refs are `!r` and `r := v`.
- Negative float: `-.d`.
- The only build error of the agent here was a dune project error: build the skeleton with dune before writing all the code.
- The stdlib has no monotonic clock; here it needed a small C stub (`foreign_stubs`), not an invented `Unix` call.
- OCaml 5 has parallelism: `Domain.spawn` / `Domain.join`. Do not claim there is a global lock.

## Speed
- Keep floats in `float array` (stored unboxed); all-float records too; a float in a mixed record, tuple or list is boxed.
- Annotate types on hot comparisons: `>` on a type unknown at compile time calls a C function, far slower than a native compare.
- Local `ref` accumulators in `for` loops, preallocated scratch arrays per worker.
- `let[@inline]` for tiny hot helpers.
- Domains are heavy: spawn once, at most about one per core (default limit 128); hand out work with `Atomic.fetch_and_add`.
- Profile on macOS with Instruments (Time Profiler); Linux `perf`.

## Traps
- arm64 can fuse `a *. b +. c` into `fmadd`. Bit-exact code: bind each product with its own `let`, then verify:
```sh
otool -tv _build/default/src/.*.objs/native/*.o | grep -ciE 'fmadd|fmsub|fnmadd|fnmsub'  # 0
```
- Refs, arrays, mutable fields are not atomic: a concurrent write is a data race. Use `Atomic`, a mutex, or one slot per worker.
- 64-bit wrapping hashes: use `Int64` (`int` is not 64-bit).
- `Printf "%.6f"` passed exact ties-to-even test vectors here.
- Dynlink: host and `.cmxs` need the same compiler and interfaces; link the host with `-linkall`.
- Plugins are never unloaded; reloading the same path gives the old code (copy to a unique name, `loadfile_private`).
- A plugin registers itself at load; there is no lookup by name. A segfault in it kills the host.
- `Dynlink.allow_only` is not a sandbox: a native plugin gets around it with its own `external`.

## Check before saying done
```sh
dune build --profile release 2>&1
dune test && dune test --profile release
dune fmt        # needs ocamlformat
```

## Sources
- ocaml/README.md, ocaml/src/, ocaml/bin/, plugins/ocaml/{meta,result}.json, REPORT.md, RESULTS.md, RESULTS-DETAILS.md
- https://ocaml.org/manual/5.5/flambda.html , https://ocaml.org/manual/5.5/parallelism.html , https://ocaml.org/docs/profiling
- https://ocaml.org/manual/5.5/native.html (downloaded copy), https://ocaml.org/manual/5.5/libdynlink.html (as cited in meta.json)
