---
name: elixir-performance
description: Read before writing or optimising Elixir code, especially CPU-bound loops, concurrency or runtime-loaded modules.
---
# Elixir in one page
## Build (tested: Elixir 1.20.5, Erlang/OTP 29.2.1, BEAM JIT)
- Production: `MIX_ENV=prod mix release`; run `_build/prod/rel/<app>/bin/<app> eval 'Mod.main(System.argv())' args`
- Dev: `mix compile`; run `mix run -e '...' -- args`
- No optimisation levels and no float flags: do not invent any. A release includes ERTS and strips beam debug chunks by default.
- Every float op is rounded on its own (no fused multiply-add, no fast-math).

## Mistakes an LLM makes
- Binary pattern size from an existing variable needs a pin: `<<x::size(^n)>>` (1.20 warns without it).
- No mutation, loops or early return: recurse, `Enum`, `for`; rebinding inside `if`/`fn` does not change the outer variable (return the value).
- `/` always returns a float: use `div/2`, `rem/2` for integers (truncated; `rem` takes the dividend's sign; floored: `Integer.floor_div/2`).
- `==` says `1 == 1.0`; use `===` when the type matters.
- Comparing different types never fails (number < atom < ... < list < bitstring): a `nil` in `>` silently gives an answer.
- Required map keys: `map.key` or a pattern, not `map[:key]` (returns `nil`).
- Known booleans: `and`, `or`, `not`, not `&&`, `||`, `!`.
- Never `String.to_atom/1` on external input (atoms are never freed).

## Speed
- Lists are linked: `length`, index access and `++` are linear. Prepend `[x | acc]`, reverse once.
- O(1) indexed reads: build a tuple once (`List.to_tuple`), read with `elem/2`. `put_elem` returns a new tuple (a copy unless the compiler can update in place): avoid in hot loops.
- Hot loops: multi-clause tail functions with scalar arguments, as `elixir/lib/backtest/indicators.ex`; BEAM body recursion is often as fast for building lists: measure.
- CPU parallelism: `Task.async_stream(units, &f/1, max_concurrency: n, ordered: true, timeout: :infinity)`.
- Data sent to processes is copied; share large read-only data once with `:persistent_term.put/2`.
- Measured (Apple M1): release, 66.7 s at 1 thread, 16.6 s at 8; 18.9x the reference in RESULTS.md. For raw float loops the BEAM is the wrong tool.

## Traps
- `Task.async_stream` default timeout is 5000 ms per task: long work needs `timeout:`.
- No Infinity or NaN: overflow and `x / 0.0` raise `ArithmeticError`.
- `:persistent_term` updates/erases are expensive (can GC every process): write once, never per item.
- On lists `Enum.sum/1` adds left to right without compensation; on ranges it uses a formula.
- Integers do not wrap: mask 64-bit hashes with `Bitwise.band(h, 0xFFFFFFFFFFFFFFFF)`.
- Plugins (hot loading): one module per name (from the file content, not the file name); only current + old versions, purge kills processes still in old code.
- Plugins: a crashing linked child ended the host; run untrusted-to-crash code in an unlinked/monitored or separate VM process. No sandbox: loaded code can read files or halt the VM. A NIF crash kills the VM.
- File mtime is in whole seconds: detect a rewritten plugin by content hash.

## Check before saying done
```sh
mix format --check-formatted
mix compile --warnings-as-errors && mix test
MIX_ENV=prod mix release
```
- Then run the release and `cmp` its output with the expected file.

## Sources
- elixir/README.md, elixir/lib, elixir/mix.exs, plugins/elixir/{meta,result}.json, REPORT.md, RESULTS.md
- https://elixir.hexdocs.pm/code-anti-patterns.html , /Kernel.html , /List.html , /Task.html , /compatibility-and-deprecations.html
- https://hexdocs.pm/mix/Mix.Tasks.Release.html
- https://www.erlang.org/doc/system/listhandling.html , /system/eff_guide_processes.html , /system/data_types.html , /apps/erts/persistent_term.html
