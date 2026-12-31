# Kujo: confirmed problems, and points that turned out documented

Every script is in [kujo-repro/](kujo-repro/) and was run on 2026-12-31 on an Apple M1, one run at a time, with `nice` (load average about 2, other services running).
Version: Kujo 1.11.0, the official macOS arm64 file (same SHA-256 as the published one, `bdfb1168...33deee0`). It is the latest release, so there is no second version to compare. The unreleased `main` branch was not built or run. Its changelog says `--jit` no longer generates machine code there; the code behind problems 2 and 4 is still in its source.
A second pass reran every script the same day: same results, times within a few percent except where a range is given.
Run everything from `notes/kujo-repro/`. "Spec" means `docs/LANGUAGE_SPEC.md` at tag `v1.11.0`.

| # | Problem | What it is |
|---|---|---|
| 1 | `--jit` and `--auto-jit` give wrong values when a loop variable name is declared again | **Bug, serious: silent wrong results** |
| 2 | Summing an array with `s = s + a[i]` stops the program | **Bug**, integers too, not only floats |
| 3 | An awaited task stops after 120 s | Not a bug: documented, we had missed the flag |
| 4 | `for n in workers - 1 { }` does not parse | **Bug in the parser or in the spec**: they disagree |
| 5 | `==` treats close floats as equal; no float-to-bits | `==`: documented choice. Bits: missing function |
| 6 | `:=` inside a hot loop is 3.4x slower | Speed problem, not wrong |
| 7 | Imported code is 5.3x slower than the same code in one file | Documented limit: imports are not compiled |
| 8 | `--auto-jit` gave no gain | Speed observation, not a bug: 7 explains the two-file case; slower on small data in one file |
| 9 | Plugin reload | Not a problem: it works; one of our notes was wrong |
| 10 | Runtime errors have no line number (`--> 0:0`) | Missing information |
| 11 | `while i < ms { }` does not parse | Parser problem: read as a struct literal |

## 1. `--jit` and `--auto-jit`: old value kept after a loop (bug)

`01-jit-loop-name.kujo`, expected 10:

```
func main() {
    for s in [1, 2] { }
    s := 10
    print(s)
}
main()
```

| Command | Output |
|---|---|
| `kujo run 01-jit-loop-name.kujo` | `10` |
| `kujo run --interpreter 01-jit-loop-name.kujo` | `10` |
| `kujo run --jit 01-jit-loop-name.kujo` | `2`, exit code 0, no error |
| `kujo run --auto-jit 01-jit-loop-name.kujo` | `10` (code not hot yet) |

`01-autojit-wrong.kujo` calls such a function 20,000 times and counts wrong answers:
`--vm` 0, `--jit` 20000, `--auto-jit` **20000**.

`01-jit-crash.kujo` is the form that stopped our program: the old value is an array, then used as an index. With `--jit`:

```
[KUJOVM001] [vm] Runtime Error: Invalid index operation
  --> 0:0
```

The notice printed before it, `unsupported opcode in chunk '<script>' at instruction 0: MakeClosure(0)`, is not the cause: runs that work print it too.

The spec (5.2) says the loop variable "does not leak after the loop completes", so 10 is right. The 1.11.0 changelog mentions a fix for loop JIT locals "that share a source name"; this case remains.

Also affected (`01-jit-variants.kujo`): `s := 10` inside a later `while`, and `for s in 3`.
Not affected (same script): `mut s := 10`, a different name, or `s` declared before the loop.

**In our program** ([kujo/main.kujo](../kujo/main.kujo), `main`), it happens twice: `for s in candles` then `s := u / nsym`, and `for r in batch` then `r := slots[i]`.
- As delivered, `--jit` stops with the error above.
- With only `s` renamed, `--jit` ends with exit code 0 and **34 of 35 result rows are wrong** (small data, step 512).
- With both renamed, the output is identical to the VM on 1 and 8 threads (small data) and on 1 thread with the real data at step 512.

**Workaround:** never reuse a loop variable name with `:=`; or write `mut`. Always compare `--jit` output with `--vm` output.

## 2. The array sum stops the program (bug)

`kujo run 02-float-sum.kujo`, expected 6:

```
func sum(a, n) {
    mut s := 0.0
    mut i := 0
    while i < n {
        s = s + a[i]
        i += 1
    }
    return s
}
print(sum([1.0, 2.0, 3.0], 3))
```
```
[KUJOVM001] [vm] Runtime Error: Type mismatch in SumIntMapUntilLocalInPlace sum
  --> 0:0

Call stack:
  0 at sum
```

Same error with `--jit`. `--interpreter` prints `6`.

`kujo run 02-float-sum-variants.kujo -- <case>`:

| Case | Result |
|---|---|
| 0: dictionary of integers | `6` |
| 1: **array of integers** | `Type mismatch in SumIntMapUntilLocalInPlace map` |
| 2: array of floats | `Type mismatch in SumIntMapUntilLocalInPlace sum` |
| 3: element in a local first | `6` |
| 4: `s += a[i]` | same error as 2 |
| 5: `s = a[i] + s` | `6` |
| 6: `for i in n { s = s + a[i] }` | `6` |
| 7: control, ordinary index error | caught by `try` |

The error is also **not caught by `try`/`except`** (cases 1, 2 and 4 are inside a `try`).

**Cause, read in the source:** `match_sum_int_map_until_local_pattern` in `src/compiler.rs` recognises the loop by its shape only, without knowing the types. It replaces it with an instruction in `src/vm.rs` that accepts only dictionaries of integers and stops on anything else instead of running the normal loop.

**Workaround:** `v := a[i]` then `s = s + v`, or `for i in n`.

## 3. An awaited task stops after 120 s (documented)

`03-scheduler-timeout.kujo` awaits a task that works for the given number of seconds.

| Command | Result |
|---|---|
| `kujo run 03-scheduler-timeout.kujo -- 1` | `task finished` |
| `kujo run 03-scheduler-timeout.kujo -- 130` | after 120 s: `[KUJOVM001] [vm] Runtime Error: Scheduler timed out after 120000ms (79384 rounds, 1 pending)` |
| `kujo run --scheduler-timeout-ms 2000 03-scheduler-timeout.kujo -- 5` | after 2 s: same error with `2000ms` |
| `kujo run --scheduler-no-timeout 03-scheduler-timeout.kujo -- 3` | `task finished` |

Written in `docs/NATIVE_API_SECURITY_POSTURE.md`, "Cooperative scheduler deadline". Our first version missed the flag: our mistake. The error message does not name the flag, which would help.

**Workaround:** `--scheduler-no-timeout`.

## 4. `for n in workers - 1 { }` (bug, or an error in the spec)

`kujo run 04-for-expression.kujo`:

```
[KUJOPARSE001] [parser] error: Expected '{' to start for loop body but found Operator("-")
  --> 04-for-expression.kujo:3:18
```

The spec says `for_stmt = "for" identifier "in" expression block`. In `src/parser.rs`, `parse_for_iterable` calls `parse_call()`, which does not read operators.

**Workaround** (`04-for-variants.kujo`, both work): `for n in (workers - 1)`, or a variable. Our notes only knew the variable.

## 5. Float equality and float bits

`kujo run 05-float-equality.kujo`:

```
0.1 + 0.2 == 0.3        true
1.0 == 0.99999999999999988true
1e-20 == 0.0            true
1e-20 == 2e-20          true
1e-20 < 2e-20           true
1e-20 > 0.0             true
```

Documented: the spec says "finite float equality retains epsilon-based comparison". The limit is fixed (about 2.2e-16), so all very small numbers are equal to each other and to zero, and `a == b` and `a < b` can both be true.

Float-to-bits: we found no such function in the standard library document or the native function names. This is a missing feature, not a bug.

**Workaround:** `!(a < b) && !(a > b)` for exact equality (not for NaN); `f64_bits` in [kujo/bt.kujo](../kujo/bt.kujo) rebuilds the bits.

## 6. `:=` inside a hot loop

`06-declare-in-loop.kujo`: 3 million multiply-adds. Milliseconds, median of 9 (3 runs of 3):

| Mode | `p := ...` inside | `mut p` before the loop | Ratio |
|---|---|---|---|
| `--vm` | 953 | 284 | 3.4x |
| `--jit` | 576 | 171 | 3.4x |
| `--auto-jit` | 582 | 175 | 3.3x |
| `--interpreter` | 1961 | 1635 | 1.2x |

Results identical. The cause was not looked for.

**Workaround:** declare with `mut` before the loop.

## 7. Two files against one

`07-two-files.kujo` imports `work07.kujo`; `07-one-file.kujo` is the same code in one file. Milliseconds, median of 3:

| Mode | Two files | One file |
|---|---|---|
| `--vm` (default) | 1110 | 210 |
| `--auto-jit` | 1119 | 117 |
| `--jit` | 1109 | 405 |
| `--interpreter` | 1111 | 1116 |

Imported code takes the same time in every mode, equal to the slow interpreter. The documentation agrees (`docs/VM_INTERPRETER_PARITY_MATRIX.md`): "Imported functions still execute as AST functions [...] this does not compile imports to bytecode." So it is a known limit, but the performance guide does not warn about it.
Also: here `--jit` is about 2x slower than the default.

Full program, small data, 1 thread, step 512, compute seconds: two files 4.11, one file 1.23. Real data at step 16 (earlier measurement, not rerun): 3399 s and 922 s.

**Workaround:** merge the files (command in [RESULTS-DETAILS.md](../RESULTS-DETAILS.md)).

## 8. `--auto-jit` and `--jit`: no gain on the first version

First version with the two renames of problem 1. Compute seconds, 1 thread, step 512. Small data: median of 3 with one rename (two renames give the same time with `--jit`); real data: one run.

| Mode | Two files, small data | One file, small data | One file, real data |
|---|---|---|---|
| `--vm` | 4.11 to 4.18 | 1.23 to 1.30 | 26.7 |
| `--auto-jit` | 4.11 | 3.90 to 4.12 | 28.8 |
| `--jit` | 4.11 | 1.84 to 1.94 | 28.8 |

With two files nothing can change: imported code is never compiled (problem 7). In one file, both flags were slower. Kujo's own help calls both experimental.
Our second version was written for `--jit` and does gain: step 16, 8 threads, rerun today: compute 22.8 s, output identical to `expected/step16.txt`. Without `--jit`: 174 s (earlier, one run).

## 9. Plugin reload

| Test | Result | What it is |
|---|---|---|
| `09-reload.kujo`: rewrite a file and import it again | new code each time | works |
| `09-reload-stress.kujo`: 200 rewrites of the same size in 37 ms | `stale 0 of 200` | works |
| `09-import-path.kujo`: import a name held in a variable | `Module not found: name` | documented: a written name |
| `09-exit.kujo`: a plugin calls `exit(3)` | the host ends with code 3 | expected |

**Our mistake:** [skills/kujo.md](../skills/kujo.md) says a change is seen only with a new size or a new date in *whole seconds*. The import sees finer changes. Only the date shown by `io_file_metadata` is in whole seconds.

**Workaround:** copy each plugin to one fixed file name, then import it; run an untrusted plugin in another process.

## 10. No line number in runtime errors

Every runtime error above says `--> 0:0`, with `--interpreter` too. `--json-runtime-diagnostics` gives `"line": 0, "column": 0, "file": null`. Only the function name is given. This is what made problem 1 long to find.

**Workaround:** `eprint` lines.

## 11. An empty loop body after a variable

`kujo run 10-empty-while.kujo` contains `while i < ms { }`:

```
[KUJOPARSE001] [parser] error: Expected '{' to start while body but found Identifier("print")
```

`while i < 0 { }` works. Cause, read in `src/parser.rs`: a name followed by `{ }` is taken as an empty struct literal.

**Workaround:** `while (i < ms) { }`.

## Not checked

- The unreleased `main` branch, Linux, Windows and Intel Macs.
- The cause of problems 1 and 6 in Kujo's source.
- The first version with `--jit` and the two renames at step 16 or step 1.
