---
name: kujo-performance
description: Use before writing, reviewing or speeding up Kujo (.kujo) code.
---
# Kujo in one page
## Build (1.11.0)
- No build step: `kujo run main.kujo -- args` (bytecode VM, default). `kujo check main.kujo` validates without running.
- No debug/release modes. `--interpreter` is the tree-walking fallback; `--jit`/`--auto-jit` are experimental.
- Heavy numeric loops do not belong here: about 940x C on this backtest (Apple M1).
## Mistakes an LLM makes
- `func`, not `fn`/`def`. `x := 1` (or `mut x := 1`) can be reassigned; `let`/`const` forbid reassignment and element mutation.
- Imports: `from bt import a, b`; export with `export func`.
- `for n in workers - 1` is a parse error (KUJOPARSE001): put the expression in a variable first.
- `push` returns the new array: `xs = push(xs, v)`.
- Strings: `substring(s, a, b)`, `to_string(x)`, `len(s)`; errors: `throw`, `try`/`except`.
- No unsigned integers, no float-to-bits builtin: `bit_and/bit_or/bit_xor/bit_shl/bit_shr`, `wrapping_mul`.
## Speed
- Bundle modules into one file: 3399 to 922 s on 1 thread, 899 to 381 s on 8 (Apple M1, identical output, one run each).
- Declare `mut` once before a hot loop, assign inside: `:=` in the body was about 3x slower on one loop.
- `--auto-jit` gave nothing here; `--jit` crashed on the first version. `--jit` and `--auto-jit` can give wrong values with no error when a loop variable name is declared again (see notes/kujo-issues.md): compare every output with the plain run.
- Threads: `spawn_task(func () { ... })` then `await await_task(h)`; these run on several cores (mini data 4.35 to 1.37 s on 8).
- Give the main script its own share of work, then await.
## Traps
- Float `==` uses an epsilon: use `<`, `<=`, `>`, `>=` when exactness matters.
- `x / 0.0` is a runtime error, not infinity. Integer overflow is a runtime error: `wrapping_mul` for hashes.
- `s = s + a[i]` with float elements stopped the VM (`SumIntMapUntilLocalInPlace`): put `a[i]` in a local first.
- Awaiting long tasks: `[KUJOVM001] Scheduler timed out after 120000ms`; use `--scheduler-timeout-ms N` or `--scheduler-no-timeout`.
- At most 16 admitted tasks per process; a 17th raises an error.
- A spawned task does not change the caller's variables; for shared counters use `shared_set` then `shared_add_int` (atomic).
- `spawn { }` is detached: no join, exit does not wait. Use `spawn_task` for results.
- `0`, `0.0`, `""`, `[]`, `{}` are falsey; `"false"` is truthy.
- Call depth is limited to 256. Source files are limited to 1,048,576 bytes.
- Plugins: `import` takes a written name, not a path; it re-runs when the file changes (same-size rewrites within a second were seen; 200 of 200).
- Plugins: an error is catchable, `exit()` ends the host; permissions (`--untrusted`, `--allow-*`) cover the whole process.
## Check before saying done
```sh
kujo check main.kujo && kujo lint main.kujo && kujo run tests.kujo
```
- Run on real data and compare the output; try 1 and N threads.
## Sources
- `kujo/`, `plugins/kujo/`, `RESULTS.md`, `RESULTS-DETAILS.md`
- https://github.com/kujolang/kujo/blob/v1.11.0/docs/LANGUAGE_SPEC.md
- https://docs.kujolang.ai/learn/language-basics/ , https://docs.kujolang.ai/learn/runtime/ , `kujo help`, `kujo help run`
