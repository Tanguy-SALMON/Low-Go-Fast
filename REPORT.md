# Report: ten languages, one backtest, one agent per language

Fair run of 24 December 2026 (workflow `wf_fd34a624-ca9`). Ten agents each wrote the same backtest from the same specification (`SPEC.md`), one language each.
This report counts what went wrong at each try, what each agent used, and how fast the programs are. It gives no verdict on which language to use.

## Bottom line

- **All ten programs give the expected output**, byte for byte: 102 of 102 benchmark runs.
- **Six languages had no compiler error at all**: V, Go, Rust, C, Swift and Zig. Objective-C had at least 18 (all in test code, warnings treated as errors),
  Blood at least 12, Nim 3 (one mistake, reported three times), Lisp 3 (all in the build script).
- **First identical output:** on the 2nd try for V, Go, Rust, C, Objective-C and Swift, the 3rd for Zig, the 4th for Nim and Lisp, the 8th for Blood.
- **Only Zig ever produced a wrong output** (2 runs, one overflow bug). Tests caught that bug and one in V. Most other test failures were mistakes in the tests themselves.
- **Agent effort:** 26,748 (Go) to 53,816 (Lisp) output tokens, 5 (Rust) to 33 (Lisp) tool calls, 7.1 (C) to 28.2 (Swift) minutes.
- **Program speed**, light build, 1 thread: 3.585 s (Swift) to 7.927 s (Go); the first five are within 6%.
- **Later sessions** changed the V figure and added a Blood redo and a patched Sweat compiler: see "Later results" below.
- Each language has one agent and one run, so these counts describe this run, not the languages in general.

## Later results: fixed V compiler, Blood redo, patched Sweat

Added after the sections below; their findings stand as measured at the time. The sessions are `blood_redo`, `v_fix` and `sweat_fix` in `results.json`.

### Current ranking: light build, 1 thread, compute time (updated 25 December 2026)

Apple M1, step 16. This table adds the later sessions to the first run; the first-run table is kept below. Sessions are separate runs, each with
controls; every figure is in `results.json`.

| Rank | Language | Compute s | Against the fastest | 8 threads, compute s | Version measured |
|---|---|---|---|---|---|
| 1 | Swift | 3.585 | 1.00x | 0.69 | first run |
| 2 | Objective-C | 3.645 | 1.02x | 0.68 | first run |
| 2 | Zig | 3.645 | 1.02x | 0.69 | first run |
| 4 | C | 3.790 | 1.06x | 0.72 | first run |
| 5 | Rust | 4.012 | 1.12x | 0.77 | first run |
| 6 | Blood | 4.463 | 1.24x | 0.86 | first run, first version (the redo is in the second table) |
| 7 | Lisp | 4.539 | 1.27x | 0.86 | first run |
| 8 | V | 4.691 | 1.31x | 0.88 | V master `e4c91e9`, plain `-prod`, no custom parameters |
| 9 | Nim | 6.233 | 1.74x | 1.18 | first run |
| 10 | Go | 7.927 | 2.21x | 1.36 | first run |
| 11 | Sweat | 24.71 | 6.89x | 4.67 | Sweat 1.2.4 |

**V has had three figures.** 3.67 s (first run) used custom parameters, among them the removal of array bounds checks. 17.40 s (V redo, plain `-prod`, V 0.5.3) was
slow because of a build problem of 0.5.3 `-prod`: the cached builtin modules are built without `-flto`, so calls such as `array.get` are not inlined. It is fixed on V master,
which gives 4.69 s. For comparison, in the same session: 0.5.3 `-prod` 17.35 s; 0.5.3 `-prod` with one added flag, `-nocache` (not ranked), 4.74 s; default build 72.30 s
(0.5.3) and 61.59 s (master); C control 3.80 s.

#### Second attempts and patched compilers (not ranked)

These had another try that the other languages did not get.

| Program | Light 1T compute s | Light 8T compute s | What it is |
|---|---|---|---|
| Blood redo, `blood-v2/` | 1.188 | 0.255 | second attempt, uses explicit vectors (`std.simd`); no other language does |
| Blood redo without `std.simd` | 3.148 | 0.613 | development variant, not delivered; the like-for-like figure for the redo |
| Sweat, patched compiler | 7.36 | 1.46 | `sweat-lang` `4a638fa`, **not an official Sweat release**; 1.2.4 gave 24.72 s and C 3.79 s in the same session |

The verifier's verdict on the Blood redo is "holds with caveats". It measured 1.19 s with `std.simd`, 3.196 s without (so about 3.2 s), and 4.386 s for the first version.
Without optimisation the redo takes 15.56 s against 27.56 s for the first version.

## Setup and method

| Item | Value |
|---|---|
| Agents in the fair run | 13: 1 specification, 10 languages, 2 bench (the first was stopped part way) |
| Model, as logged | `claude-opus-5-6`, effort medium, for all 13 |
| Task | Program, tests, two builds (`none` = no optimisation, `light`), output identical to `expected/` |
| Concurrency | At most 8 at once. Lisp started when C ended, Blood when Go ended |
| Documentation | Each agent was told to use its language's official documentation, and that its attempts and errors would be counted |
| Program benchmark | Built on an M5 Mac, run on an M1 Mac (see "Program metrics") |

**How things are counted**

- **Attempt:** one build, one type check (`blood check`), one run of a test suite, or one verification run (the program is run and its file compared with the expected one).
- **Try:** one tool call that contains at least one attempt. Agents often put several attempts in one call.
- **Failed:** judged from the printed output, not from the exit status, because many commands were chained or piped. A call can be logged as a success with a failed test inside.
- **Errors:** error messages of the compiler or build tool, as printed. The same mistake reported by two builds counts twice. A `+` means the output was cut or filtered: the count is a lower bound.
- **First clean build:** the first try after which both `none` and `light` have built without error.
- **Not counted:** linters, formatters and static analysis; runs with no comparison (wrong-argument probes, small sanitizer runs); diagnostic probes (most of Lisp's calls); Nim's build of its own formatter; `cargo doc`.

## Errors and tries per language

| Language | Tries | Attempts | Failed | Build and check attempts (failed) | Test attempts (failed) | Verification runs (failed) | Compiler and build errors | Warnings | Test failures | Output mismatches |
|---|---|---|---|---|---|---|---|---|---|---|
| V | 4 | 17 | 2 | 5 (0) | 3 (2) | 9 (0) | 0 | 0 | 2 | 0 |
| Go | 3 | 19 | 1 | 4 (0) | 5 (1) | 10 (0) | 0 | 0 | 1 | 0 |
| Rust | 3 | 8 | 0 | 2 (0) | 1 (0) | 5 (0) | 0 | 0 | 0 | 0 |
| C | 5 | 18 | 0 | 6 (0) | 5 (0) | 7 (0) | 0 | 6 | 0 | 0 |
| Objective-C | 4 | 20 | 3 | 5 (0) | 4 (3) | 11 (0) | 18+ | 0 | 1 | 0 |
| Swift | 5 | 19 | 1 | 8 (0) | 3 (1) | 8 (0) | 0 | 0 | 1 | 0 |
| Zig | 5 | 19 | 4 | 6 (0) | 4 (2) | 9 (2) | 0 | 0 | 10 | 2 |
| Nim | 6 | 26 | 4 | 11 (3) | 4 (1) | 11 (0) | 3 | 6 | 1 | 0 |
| Lisp | 6 | 22 | 6 | 6 (2) | 6 (4) | 10 (0) | 3 | 0 | 1 | 0 |
| Blood | 11 | 30 | 9 | 17 (8) | 3 (1) | 10 (0) | 12+ | 0 | 0 | 0 |
| **Total** | 52 | 198 | 30 | 70 (13) | 38 (15) | 90 (2) | 36+ | 12 | 17 | 2 |
| **Median** | 5 | 19 | 2.5 | 6 (0) | 4 (1) | 9.5 (0) | 0 | 0 | 1 | 0 |
| **Mean** | 5.2 | 19.8 | 3.0 | 7.0 (1.3) | 3.8 (1.5) | 9.0 (0.2) | 3.6 | 1.2 | 1.7 | 0.2 |

Medians and means are over the ten languages and use the lower bounds as they are.

**Where the errors were**

| Language | Errors | Where |
|---|---|---|
| Objective-C | 18+ | All in test code: warnings that its Makefile turns into errors |
| Blood | 12+ | 7+ in the program (one of them printed 3 times: by the check and by both builds), 4 in test code, 1 wrong compiler option |
| Nim | 3 | One missing default value in the program, seen in 3 builds |
| Lisp | 3 | All in the build script, none in the Lisp program |
| V, Go, Rust, C, Swift, Zig | 0 | |

**How many tries it took**

| Language | First clean build of both modes: try (attempt) | First passing test run: try | First identical output: try (attempt) |
|---|---|---|---|
| V | 1 (2) | 3 | 2 (7) |
| Go | 1 (2) | 2 | 2 (6) |
| Rust | 1 (2) | 2 | 2 (4) |
| C | 1 (2) | 1 | 2 (9) |
| Objective-C | 1 (2) | 4 | 2 (6) |
| Swift | 1 (2) | 2 | 2 (5) |
| Zig | 2 (2) | 3 | 3 (11) |
| Nim | 3 (6) | 3 | 4 (10) |
| Lisp | 4 (6) | 5 | 4 (7) |
| Blood | 8 (14) | 8 | 8 (15) |

- The V `light` build of tries 1 and 2 still used TinyCC, so its first real clang `-O1` build is in try 3. The output was the same.
- Lisp lost its first tries to its environment. SBCL hung in garbage collection because processes started from the agent's session inherit a debugger port. A larger memory setting avoided it.
- Blood has a separate `check` command, and its agent used it before building: 7 tries passed before the first clean build of both modes.

### Errors at every try

Each cell is `compiler errors / test failures / output mismatches`. A `*` marks a try that failed without any of the three: a hang (Lisp) or "no matching tests" (Blood).

| Language | Try 1 | Try 2 | Try 3 | Try 4 | Try 5 | Try 6 | Try 7 | Try 8 | Try 9 | Try 10 | Try 11 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| V | 0 / 1 / 0 | 0 / 1 / 0 | 0 / 0 / 0 | 0 / 0 / 0 |   |   |   |   |   |   |   |
| Go | 0 / 1 / 0 | 0 / 0 / 0 | 0 / 0 / 0 |   |   |   |   |   |   |   |   |
| Rust | 0 / 0 / 0 | 0 / 0 / 0 | 0 / 0 / 0 |   |   |   |   |   |   |   |   |
| C | 0 / 0 / 0 | 0 / 0 / 0 | 0 / 0 / 0 | 0 / 0 / 0 | 0 / 0 / 0 |   |   |   |   |   |   |
| Objective-C | 14+ / 0 / 0 | 4 / 0 / 0 | 0 / 1 / 0 | 0 / 0 / 0 |   |   |   |   |   |   |   |
| Swift | 0 / 1 / 0 | 0 / 0 / 0 | 0 / 0 / 0 | 0 / 0 / 0 | 0 / 0 / 0 |   |   |   |   |   |   |
| Zig | 0 / 0 / 0 | 0 / 10 / 2 | 0 / 0 / 0 | 0 / 0 / 0 | 0 / 0 / 0 |   |   |   |   |   |   |
| Nim | 1 / 0 / 0 | 2 / 1 / 0 | 0 / 0 / 0 | 0 / 0 / 0 | 0 / 0 / 0 | 0 / 0 / 0 |   |   |   |   |   |
| Lisp | 0 / 0 / 0 * | 0 / 0 / 0 * | 0 / 1 / 0 | 1 / 0 / 0 | 2 / 0 / 0 | 0 / 0 / 0 |   |   |   |   |   |
| Blood | 1+ / 0 / 0 | 2 / 0 / 0 | 1 / 0 / 0 | 3 / 0 / 0 | 0 / 0 / 0 | 0 / 0 / 0 * | 4 / 0 / 0 | 0 / 0 / 0 | 1 / 0 / 0 | 0 / 0 / 0 | 0 / 0 / 0 |

## Every attempt, in order

"Call" is the number of the tool call in the agent's log; missing numbers are calls with no attempt. One row can hold several runs of the same kind.

### V

| Try | Call | Time (UTC) | Kind | What was run | Runs | Result | Errors | Warnings | Test failures | Mismatches | Message |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 9 | 15:55:14 | build | none | 1 | ok | 0 | 0 | 0 | 0 |  |
| 1 | 9 | 15:55:14 | build | light (`-O1`, still TinyCC) | 1 | ok | 0 | 0 | 0 | 0 |  |
| 1 | 9 | 15:55:14 | test | `v test .` | 1 | failed | 0 | 0 | 1 | 0 | 1 of 5 test files: `V panic: array.get: index out of range (i,a.len):-1, 72` in `Job.work` (a bug in the program: wrong assumption on what the atomic add returns) |
| 2 | 10 | 15:55:39 | build | none, light | 2 | ok | 0 | 0 | 0 | 0 |  |
| 2 | 10 | 15:55:39 | test | `v test .` | 1 | failed | 0 | 0 | 1 | 0 | 1 of 5 test files: `assert sum_results(single).trades > 0`, left value 0 (synthetic test candles gave no trade) |
| 2 | 10 | 15:55:39 | verify | none and light, 10 and 1 threads, step 16 | 4 | ok | 0 | 0 | 0 | 0 |  |
| 3 | 11 | 15:59:34 | build | light, now `-cc clang -O1` | 1 | ok | 0 | 0 | 0 | 0 |  |
| 3 | 11 | 15:59:34 | test | `v test .` | 1 | ok | 0 | 0 | 0 | 0 |  |
| 3 | 11 | 15:59:34 | verify | light, 10 and 1 threads, step 16 | 2 | ok | 0 | 0 | 0 | 0 |  |
| 4 | 12 | 16:00:34 | verify | light 10 and 1 threads, none 10 threads, step 1 | 3 | ok | 0 | 0 | 0 | 0 |  |

V passes `-w` to the C compiler, so warnings at the C level are hidden.

### Go

| Try | Call | Time (UTC) | Kind | What was run | Runs | Result | Errors | Warnings | Test failures | Mismatches | Message |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 2 | 15:54:35 | build | none, light | 2 | ok | 0 | 0 | 0 | 0 |  |
| 1 | 2 | 15:54:35 | test | `go test ./...` | 1 | failed | 0 | 0 | 1 | 0 | `TestATR`: got 2 and 3.0714285714285716, want 2 and 3 (wrong expected value in the test). The second suite did not start (`&&`) |
| 2 | 3 | 15:54:48 | test | default flags, then `-N -l` | 2 | ok | 0 | 0 | 0 | 0 |  |
| 2 | 3 | 15:54:48 | verify | none and light, 1 and 10 threads, step 16; light 10 threads, step 1 | 5 | ok | 0 | 0 | 0 | 0 |  |
| 3 | 6 | 15:56:58 | build | none, light (after removing one fused instruction found in the light binary) | 2 | ok | 0 | 0 | 0 | 0 |  |
| 3 | 6 | 15:56:58 | test | default flags, then `-N -l` | 2 | ok | 0 | 0 | 0 | 0 |  |
| 3 | 6 | 15:56:58 | verify | the same five outputs | 5 | ok | 0 | 0 | 0 | 0 |  |

Call 4 found one fused multiply-subtract instruction in the light binary. The output was already identical; the source was changed in call 6 anyway.

### Rust

| Try | Call | Time (UTC) | Kind | What was run | Runs | Result | Errors | Warnings | Test failures | Mismatches | Message |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 2 | 15:54:54 | build | none, light | 2 | ok | 0 | 0 | 0 | 0 |  |
| 2 | 3 | 15:55:01 | test | `cargo test` (29 tests) | 1 | ok | 0 | 0 | 0 | 0 |  |
| 2 | 3 | 15:55:01 | verify | none and light, 10 and 1 threads, step 16 | 4 | ok | 0 | 0 | 0 | 0 |  |
| 3 | 4 | 15:55:03 | verify | light, 10 threads, step 1 | 1 | ok | 0 | 0 | 0 | 0 |  |

Call 2 is logged as failed only because `cargo fmt` and `cargo clippy` are not installed. Both builds in it succeeded.

### C

| Try | Call | Time (UTC) | Kind | What was run | Runs | Result | Errors | Warnings | Test failures | Mismatches | Message |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 3 | 15:55:43 | build | none, light | 2 | ok | 0 | 0 | 0 | 0 |  |
| 1 | 3 | 15:55:43 | test | test suite in none and light (117 checks each) | 2 | ok | 0 | 6 | 0 | 0 | passes with warnings: 3 distinct, each in both builds, all in test code: `implicit conversion increases floating-point precision: 'float' to 'double' [-Wdouble-promotion]` |
| 2 | 4 | 15:55:52 | build | none, light, from clean | 2 | ok | 0 | 0 | 0 | 0 |  |
| 2 | 4 | 15:55:52 | test | test suite in none and light | 2 | ok | 0 | 0 | 0 | 0 |  |
| 2 | 4 | 15:55:52 | verify | none and light, 1 and 10 threads, step 16 | 4 | ok | 0 | 0 | 0 | 0 |  |
| 3 | 5 | 15:55:57 | build | two sanitizer builds (address and undefined, thread) | 2 | ok | 0 | 0 | 0 | 0 |  |
| 3 | 5 | 15:55:57 | test | test suite with sanitizers | 1 | ok | 0 | 0 | 0 | 0 |  |
| 4 | 6 | 15:58:02 | verify | light, 10 threads, step 1 | 1 | ok | 0 | 0 | 0 | 0 |  |
| 5 | 7 | 15:58:52 | verify | light, 1 and 10 threads, step 16 (run in call 6, compared in call 7) | 2 | ok | 0 | 0 | 0 | 0 |  |

### Objective-C

| Try | Call | Time (UTC) | Kind | What was run | Runs | Result | Errors | Warnings | Test failures | Mismatches | Message |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 2 | 15:55:16 | build | none, light | 2 | ok | 0 | 0 | 0 | 0 |  |
| 1 | 2 | 15:55:16 | test | `make test`: does not compile | 1 | failed | 14+ | 0 | 0 | 0 | `passing no argument for the '...' parameter of a variadic macro is a C23 extension [-Werror,-Wvariadic-macro-arguments-omitted]`, the only message visible. 20,012 characters of the output were cut, so 14 is a lower bound |
| 2 | 3 | 15:55:36 | test | `make test`: does not compile | 1 | failed | 4 | 0 | 0 | 0 | `declaration shadows a variable in the global scope [-Wshadow]` (1); `implicit conversion from nullable pointer ... to non-nullable pointer type [-Wnullable-to-nonnull-conversion]` (3) |
| 2 | 3 | 15:55:36 | build | sanitizer build | 1 | ok | 0 | 0 | 0 | 0 |  |
| 2 | 3 | 15:55:36 | verify | none and light, 1 and 10 threads, sanitizer 10 threads, step 16; light 10 threads, step 1 | 6 | ok | 0 | 0 | 0 | 0 |  |
| 3 | 4 | 15:58:41 | test | `make test` | 1 | failed | 0 | 0 | 1 | 0 | 1 of 20: `testOutputDoesNotDependOnThreads`: "0" is not greater than "0" (synthetic test candles gave no trade) |
| 4 | 5 | 15:58:53 | test | `make test` | 1 | ok | 0 | 0 | 0 | 0 |  |
| 4 | 5 | 15:58:53 | build | none, light, from clean | 2 | ok | 0 | 0 | 0 | 0 |  |
| 4 | 5 | 15:58:53 | verify | none and light, 1 and 10 threads, step 16; light 10 threads, step 1 | 5 | ok | 0 | 0 | 0 | 0 |  |

### Swift

| Try | Call | Time (UTC) | Kind | What was run | Runs | Result | Errors | Warnings | Test failures | Mismatches | Message |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 2 | 15:54:27 | build | debug, release | 2 | ok | 0 | 0 | 0 | 0 |  |
| 1 | 2 | 15:54:27 | test | `swift test` | 1 | failed | 0 | 0 | 1 | 0 | 1 of 22: `resultsDoNotDependOnThreads`: `Expectation failed: single.contains { $0.trades > 0 }` (synthetic test candles gave no trade) |
| 2 | 3 | 15:55:12 | test | `swift test` | 1 | ok | 0 | 0 | 0 | 0 |  |
| 2 | 3 | 15:55:12 | verify | light 10 and 1 threads, none 10 threads, step 16 | 3 | ok | 0 | 0 | 0 | 0 |  |
| 3 | 7 | 16:03:20 | build | debug, release, release again with `-v` (output filtered by `grep`), debug | 4 | ok | 0 | 0 | 0 | 0 |  |
| 3 | 7 | 16:03:20 | test | `swift test` | 1 | ok | 0 | 0 | 0 | 0 |  |
| 3 | 7 | 16:03:20 | verify | light 10 threads, step 1; light 1 and 10 threads, step 16 | 3 | ok | 0 | 0 | 0 | 0 |  |
| 4 | 8 | 16:03:22 | verify | none, 10 and 1 threads, step 16 (background, result read in calls 11 and 12) | 2 | ok | 0 | 0 | 0 | 0 |  |
| 5 | 9 | 16:04:48 | build | debug, release in a scratch folder, to read the flags | 2 | ok | 0 | 0 | 0 | 0 |  |

Call 3 also had 1 formatter (lint) error, not counted. The slow part was the unoptimised 1-thread run, left in the background from call 8 to call 12.

### Zig

| Try | Call | Time (UTC) | Kind | What was run | Runs | Result | Errors | Warnings | Test failures | Mismatches | Message |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 7 | 15:57:26 | build | none | 1 | ok | 0 | 0 | 0 | 0 |  |
| 2 | 8 | 15:58:05 | build | light | 1 | ok | 0 | 0 | 0 | 0 |  |
| 2 | 8 | 15:58:05 | test | debug, then safe | 2 | 2 of 2 failed | 0 | 0 | 10 | 0 | 5 of 27 in each mode (2 failed, 3 crashed): `panic: integer overflow` in `roundToMicros` (3, a bug in the program: `@max` inferred a u31); `expected 3333.3333333333335, found 3333.333333333333` (1, wrong expected value); the thread-count test (1) |
| 2 | 8 | 15:58:05 | verify | light, 10 and 1 threads, step 16 | 2 | 2 of 2 failed | 0 | 0 | 0 | 2 | same `panic: integer overflow` while writing the results; `cmp: EOF` |
| 3 | 9 | 16:00:14 | test | debug, then safe | 2 | ok | 0 | 0 | 0 | 0 |  |
| 3 | 9 | 16:00:14 | build | none, light | 2 | ok | 0 | 0 | 0 | 0 |  |
| 3 | 9 | 16:00:14 | verify | light, 10 and 1 threads, step 16 | 2 | ok | 0 | 0 | 0 | 0 |  |
| 4 | 10 | 16:01:48 | verify | none 10 and 1 threads, step 16; light 10 threads, step 1 | 3 | ok | 0 | 0 | 0 | 0 |  |
| 5 | 12 | 16:03:18 | build | none, light | 2 | ok | 0 | 0 | 0 | 0 |  |
| 5 | 12 | 16:03:18 | verify | none and light, 10 threads, step 16 | 2 | ok | 0 | 0 | 0 | 0 |  |

### Nim

| Try | Call | Time (UTC) | Kind | What was run | Runs | Result | Errors | Warnings | Test failures | Mismatches | Message |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 4 | 15:54:46 | build | none | 1 | failed | 1 | 0 | 0 | 0 | `The Options type doesn't have a default value. The following fields must be initialized: threads, step.` |
| 2 | 5 | 15:54:55 | build | none, light | 2 | 2 of 2 failed | 2 | 0 | 0 | 0 | the same error in both: the edit meant to fix it was not applied (`no such file or directory: build/m.nim`) |
| 2 | 5 | 15:54:55 | test | `tests/tall.nim` | 1 | failed | 0 | 6 | 1 | 0 | `Check failed: formatFixed6(4503599627370496.0) == "4503599627370496.500000"` (wrong value in the test); warnings: `imported and not used [UnusedImport]` (6, test code) |
| 3 | 6 | 15:55:05 | build | none, light | 2 | ok | 0 | 0 | 0 | 0 |  |
| 3 | 6 | 15:55:05 | test | `tests/tall.nim` | 1 | ok | 0 | 0 | 0 | 0 |  |
| 4 | 7 | 15:55:25 | build | light, none, forced (output filtered by `grep` for warnings and errors) | 2 | ok | 0 | 0 | 0 | 0 |  |
| 4 | 7 | 15:55:25 | verify | light and none, 10 and 1 threads, step 16 | 4 | ok | 0 | 0 | 0 | 0 |  |
| 5 | 8 | 16:00:07 | build | none, light, forced | 2 | ok | 0 | 0 | 0 | 0 |  |
| 5 | 8 | 16:00:07 | test | the suite in the light mode | 1 | ok | 0 | 0 | 0 | 0 |  |
| 5 | 8 | 16:00:07 | verify | light 10 threads, step 1 and step 16 | 2 | ok | 0 | 0 | 0 | 0 |  |
| 6 | 9 | 16:01:21 | build | none, light | 2 | ok | 0 | 0 | 0 | 0 |  |
| 6 | 9 | 16:01:21 | test | `tests/tall.nim` | 1 | ok | 0 | 0 | 0 | 0 |  |
| 6 | 9 | 16:01:21 | verify | light 1 and 10 threads, none 10 and 1 threads, step 16; light 10 threads, step 1 | 5 | ok | 0 | 0 | 0 | 0 |  |

Nim also passes `-w` to the C compiler. The output of call 7 was filtered, so warnings there could be missing.

### Lisp

| Try | Call | Time (UTC) | Kind | What was run | Runs | Result | Errors | Warnings | Test failures | Mismatches | Message |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 9 | 16:05:24 | test | `build.lisp test` | 1 | failed | 0 | 0 | 0 | 0 | hang at 100% CPU, stopped by the 120 s limit, no message (environment: see the text) |
| 2 | 12 | 16:07:39 | test | `build.lisp test` | 1 | failed | 0 | 0 | 0 | 0 | the same hang |
| 3 | 24 | 16:16:17 | test | the same, with `--dynamic-space-size 16GB` | 1 | failed | 0 | 0 | 1 | 0 | 1 of 58: `THREADS.SAME-RESULTS`, expected T, actual NIL (synthetic test candles gave no trade) |
| 4 | 25 | 16:16:26 | test | `build.lisp test` | 1 | failed | 1 | 0 | 0 | 0 | `The name "LANGBENCH" does not designate any package` (build script: two source files mapped to one compiled file) |
| 4 | 25 | 16:16:26 | build | none, light | 2 | ok | 0 | 0 | 0 | 0 |  |
| 4 | 25 | 16:16:26 | verify | light and none, 10 and 1 threads, step 16 | 4 | ok | 0 | 0 | 0 | 0 |  |
| 5 | 26 | 16:16:58 | test | `build.lisp test` | 1 | ok | 0 | 0 | 0 | 0 |  |
| 5 | 26 | 16:16:58 | build | none, light | 2 | 2 of 2 failed | 2 | 0 | 0 | 0 | `Could not save core`: `out/lisp-none/langbench: No such file or directory`, same for light (build script: the output folder was not created) |
| 6 | 30 | 16:18:24 | test | `build.lisp test` | 1 | ok | 0 | 0 | 0 | 0 |  |
| 6 | 30 | 16:18:24 | build | none, light | 2 | ok | 0 | 0 | 0 | 0 |  |
| 6 | 30 | 16:18:24 | verify | light and none, 10 and 1 threads, step 16; light and none 10 threads, step 1 | 6 | ok | 0 | 0 | 0 | 0 |  |

The calls between 12 and 24 are probes to find the cause of the hang. One of them, call 14, also hung.

### Blood

| Try | Call | Time (UTC) | Kind | What was run | Runs | Result | Errors | Warnings | Test failures | Mismatches | Message |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 16 | 16:03:02 | check | `blood check` | 1 | failed | 1+ | 0 | 0 | 0 | `syntax_error: trailing brace closure cannot be written unparenthesized in a for header`. The compiler says 2 more messages are hidden, so 1 is a lower bound |
| 2 | 17 | 16:03:05 | check | `blood check --all-errors` | 1 | failed | 2 | 0 | 0 | 0 | `view_escapes: borrowed view`; `unsupported construct: a requires or ensures clause must be a pure bool expression` |
| 3 | 18 | 16:03:11 | check | `blood check --all-errors` | 1 | failed | 1 | 0 | 0 | 0 | `dot_call: no method .to_owned on str` |
| 4 | 19 | 16:03:16 | check | `blood check --all-errors` | 1 | failed | 1 | 0 | 0 | 0 | `view_escapes: borrowed view` |
| 4 | 19 | 16:03:16 | build | none, light | 2 | 2 of 2 failed | 2 | 0 | 0 | 0 | the same error in both. The four verification runs that followed had no binary to start: not counted |
| 5 | 20 | 16:03:24 | check | `blood check --all-errors` | 1 | ok | 0 | 0 | 0 | 0 | then stopped by the linter: 1 warning, 3 advices |
| 6 | 21 | 16:03:36 | check | `blood check` | 1 | ok | 0 | 0 | 0 | 0 |  |
| 6 | 21 | 16:03:36 | test | `blood test` | 1 | failed | 0 | 0 | 0 | 0 | `refused: no matching tests` (no test written yet) |
| 7 | 22 | 16:04:12 | check | `blood check` | 1 | failed | 4 | 0 | 0 | 0 | in test code: `view_escapes` (2), `use_after_move` (1), `type_mismatch` (1) |
| 8 | 23 | 16:04:17 | check | `blood check` | 1 | ok | 0 | 0 | 0 | 0 |  |
| 8 | 23 | 16:04:17 | test | `blood test` (24 tests) | 1 | ok | 0 | 0 | 0 | 0 |  |
| 8 | 23 | 16:04:17 | build | none, light | 2 | ok | 0 | 0 | 0 | 0 |  |
| 8 | 23 | 16:04:17 | verify | none and light, 10 and 1 threads, step 16 | 4 | ok | 0 | 0 | 0 | 0 |  |
| 9 | 24 | 16:06:58 | build | light with `--emit ir`, to inspect the code | 1 | failed | 1 | 0 | 0 | 0 | `--emit-ir exports plain bootstrap IR and cannot combine with --opt` (a wrong option, not a source error) |
| 9 | 24 | 16:06:58 | check | `blood check` | 1 | ok | 0 | 0 | 0 | 0 |  |
| 9 | 24 | 16:06:58 | test | `blood test` | 1 | ok | 0 | 0 | 0 | 0 |  |
| 9 | 24 | 16:06:58 | build | none, light | 2 | ok | 0 | 0 | 0 | 0 |  |
| 9 | 24 | 16:06:58 | verify | none and light, 10 and 1 threads, step 16; light 10 threads, step 1 | 5 | ok | 0 | 0 | 0 | 0 |  |
| 10 | 25 | 16:09:35 | verify | light, 100 threads, step 16 | 1 | ok | 0 | 0 | 0 | 0 |  |
| 11 | 26 | 16:09:42 | check | `blood check` | 1 | ok | 0 | 0 | 0 | 0 |  |

The linter also refused the code in calls 18 and 19, with the same errors as the compiler.

### Where output was cut or filtered

| Language | Call | What happened | Effect |
|---|---|---|---|
| Objective-C | 2 | 20,012 characters of compiler output cut | 14 errors is a lower bound |
| Blood | 16 | The compiler hid 2 more messages | 1 error is a lower bound |
| Nim | 7 | Filtered by `grep` for warnings and errors | Both builds then ran correctly |
| Swift | 7, 9 | Filtered by `grep` | Other warnings could be missing |

Other cut outputs (V call 2, Blood calls 3 and 4) were documentation, not attempts.

## Agent metrics per language

### Time, requests and calls

| Language | Model | Start to end (UTC) | Wall time (min) | Of which model requests (min) | Model requests | Tool calls | Failed tool calls |
|---|---|---|---|---|---|---|---|
| V | claude-opus-5-6 | 15:52:03 to 16:05:00 | 13.0 | 3.6 | 10 | 13 | 0 |
| Go | claude-opus-5-6 | 15:52:03 to 16:00:18 | 8.3 | 3.0 | 6 | 7 | 1 |
| Rust | claude-opus-5-6 | 15:52:03 to 16:00:20 | 8.3 | 3.2 | 4 | 5 | 1 |
| C | claude-opus-5-6 | 15:52:03 to 15:59:08 | 7.1 | 4.2 | 7 | 8 | 0 |
| Objective-C | claude-opus-5-6 | 15:52:03 to 16:01:25 | 9.4 | 4.0 | 6 | 6 | 1 |
| Swift | claude-opus-5-6 | 15:52:03 to 16:20:13 | 28.2 | 3.4 | 11 | 13 | 0 |
| Zig | claude-opus-5-6 | 15:52:03 to 16:04:16 | 12.2 | 4.1 | 11 | 13 | 0 |
| Nim | claude-opus-5-6 | 15:52:03 to 16:04:30 | 12.5 | 3.6 | 9 | 10 | 2 |
| Lisp | claude-opus-5-6 | 15:59:08 to 16:20:03 | 20.9 | 6.9 | 30 | 33 | 1 |
| Blood | claude-opus-5-6 | 16:00:19 to 16:09:57 | 9.6 | 4.1 | 18 | 27 | 7 |
| **Total** | | | 129.3 | 40.3 | 112 | 135 | 13 |
| **Median** | | | 10.9 | 3.8 | 9.5 | 11.5 | 1 |
| **Mean** | | | 12.9 | 4.0 | 11.2 | 13.5 | 1.3 |

- Wall time runs from the moment the task was delivered to the last log line. It includes waiting for builds and runs, on a Mac shared by up to 8 agents.
- The total is the sum of the agents' times, not elapsed time.
- "Failed tool calls" is the log's own error flag. It misses failures inside chained commands, so it is not the number of failed attempts.

### Tokens

| Language | Input (uncached) | Output (thinking included) | Of which thinking | Cache read | Cache write |
|---|---|---|---|---|---|
| V | 20 | 29,595 | 5,398 | 649,310 | 104,533 |
| Go | 12 | 26,748 | 2,621 | 282,639 | 63,705 |
| Rust | 8 | 28,166 | 2,857 | 148,432 | 63,833 |
| C | 14 | 37,082 | 3,250 | 398,867 | 88,512 |
| Objective-C | 12 | 34,664 | 3,451 | 320,743 | 83,074 |
| Swift | 22 | 28,514 | 4,262 | 594,437 | 149,213 |
| Zig | 22 | 35,813 | 4,369 | 834,402 | 105,266 |
| Nim | 18 | 29,762 | 4,996 | 559,624 | 94,525 |
| Lisp | 62 | 53,816 | 14,120 | 2,879,424 | 157,644 |
| Blood | 36 | 32,954 | 4,336 | 2,640,263 | 196,551 |
| **Total** | 226 | 337,114 | 49,660 | 9,308,141 | 1,106,856 |
| **Median** | 19 | 31,358 | 4,299 | 577,030 | 99,529 |
| **Mean** | 23 | 33,711 | 4,966 | 930,814 | 110,686 |

- Usage is counted once per message, from its last log line.
- **Output counts look complete:** every line of a message carries the same number, every message ended normally with a tool call, and tool text divided by non-thinking output tokens is 2.1 to 2.4 characters per token for all ten agents.
- **Cost is not recorded** in these logs, so none is given.

### Tool calls by tool

| Language | Bash | StructuredOutput (final answer) | WebFetch | ToolSearch |
|---|---|---|---|---|
| V | 12 | 1 | 0 | 0 |
| Go | 6 | 1 | 0 | 0 |
| Rust | 4 | 1 | 0 | 0 |
| C | 7 | 1 | 0 | 0 |
| Objective-C | 5 | 1 | 0 | 0 |
| Swift | 12 | 1 | 0 | 0 |
| Zig | 12 | 1 | 0 | 0 |
| Nim | 9 | 1 | 0 | 0 |
| Lisp | 29 | 1 | 2 | 1 |
| Blood | 26 | 1 | 0 | 0 |
| **Total** | 122 | 10 | 2 | 1 |

### Specification and bench agents of the fair run

| Agent | Model | Start to end (UTC) | Wall time (min) | Model requests | Tool calls | By tool | Failed tool calls | Input | Output | Thinking | Cache read | Cache write |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Specification | claude-opus-5-6 | 15:51:05 to 15:52:03 | 1.0 | 5 | 6 | Bash 4, Read 1, StructuredOutput 1 | 0 | 10 | 6,198 | 1,357 | 168,918 | 56,523 |
| First bench agent, stopped | claude-opus-5-6 | 16:20:13 to 16:26:12 | 6.0 | 9 | 26 | Bash 23, PushNotification 1, ToolSearch 2 | 2 | 22 | 11,754 | 1,961 | 672,061 | 145,423 |
| Final bench agent | claude-opus-5-6 | 16:26:32 to 16:58:57 | 32.4 | 21 | 40 | Bash 39, StructuredOutput 1 | 4 | 42 | 39,193 | 9,847 | 2,768,378 | 867,789 |

- The first bench agent was stopped part way. It ran the programs on the M5 Mac; its files are in `out/bench-m5-stopped/` and are not used in the results.
- The final bench agent wrote `RESULTS.md`.

## Earlier stopped runs

| Run | Content | Used here |
|---|---|---|
| `wf_fa5d7d70-8ce` | One V agent for an earlier version of this benchmark, stopped by the user | Metrics below, marked stopped |
| `wf_f5f50d8e-db6` | 7 agents working on strategy pages | No, unrelated |
| `wf_f730f50c-94d` | 2 agents working on cache invalidation | No, unrelated |

| Agent | Model | Start to end (UTC) | Wall time (min) | Model requests | Tool calls | By tool | Failed tool calls | Input | Output | Thinking | Cache read | Cache write |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| V reference, stopped | claude-opus-5-5 | 15:47:38 to 15:50:25 | 2.8 | 14 | 20 | Bash 11, Read 2, Write 7 | 1 | 28 | 18,953 | 3,548 | 947,281 | 97,611 |

- This agent built `light` three times without a visible error (calls 18, 19 and 20, filtered output) and `none` once (call 17). It ran no test and no verification.
- Its last request was interrupted, so the tokens of that request are missing.
- It worked under other rules: it read the project's V guides and looked at a Go version. It is not comparable with the fair run.
- The folder `BenchLanguages-earlier-run` also holds Go and Rust programs. No agent log for them was among the inputs, so nothing is reported on them.

## Program metrics

The rest of this section is `RESULTS.md`, copied by script, with only the heading levels changed. Its medians for load, compute, wall time, memory, build time and
binary size were recomputed from `out/bench/runs.tsv` (102 rows) and `builds.tsv` (60 rows) and agree.


Runs of 24 December 2026: 1,008 units (`step` 16) of the backtest in `SPEC.md`. All 102 runs gave the expected file, byte for byte.

### Ranking: light build, 1 thread, compute time

| Rank | Language | Compute s | Against the fastest | 8 threads, compute s |
|---|---|---|---|---|
| 1 | Swift | 3.585 | 1.00x | 0.69 |
| 2 | Objective-C | 3.645 | 1.02x | 0.68 |
| 2 | Zig | 3.645 | 1.02x | 0.69 |
| 4 | V | 3.667 | 1.02x | 0.69 |
| 5 | C | 3.790 | 1.06x | 0.72 |
| 6 | Rust | 4.012 | 1.12x | 0.77 |
| 7 | Blood | 4.463 | 1.24x | 0.86 |
| 8 | Lisp | 4.539 | 1.27x | 0.86 |
| 9 | Nim | 6.233 | 1.74x | 1.18 |
| 10 | Go | 7.927 | 2.21x | 1.36 |

The first five are within 6%. The differences listed under "Is the comparison fair" could account for a gap that small (not tested), so read
them as one group. "Light" is not the same optimisation level everywhere: Swift, Zig and Go run at their normal optimised level, because they
have no lighter one.

Without optimisation the order changes completely: Lisp 6.5 s, then Objective-C, C, Go, V and Zig at 17 to 20 s, Blood 28 s, Rust 39 s, Nim 44 s,
Swift 539 s (150 times its light build).

### Light build

| Language | Build s | Load s | 1T compute s | 1T wall s | 1T runs | 8T compute s | 8T wall s | 8T speed-up | Peak MB 1T / 8T | Binary KB | Output identical |
|---|---|---|---|---|---|---|---|---|---|---|---|
| V | 4.68 | 0.13 | 3.67 | 3.83 | 3 | 0.69 | 0.85 | 5.3x | 37 / 53 | 1148 | yes |
| Go | 1.47 | 0.10 | 7.93 | 8.05 | 3 | 1.36 | 1.49 | 5.8x | 28 / 49 | 2439 | yes |
| Rust | 0.53 | 0.07 | 4.01 | 4.11 | 3 | 0.77 | 0.86 | 5.2x | 29 / 58 | 585 | yes |
| C | 0.32 | 0.07 | 3.79 | 3.88 | 3 | 0.72 | 0.81 | 5.3x | 26 / 51 | 37 | yes |
| Objective-C | 0.33 | 0.07 | 3.65 | 3.75 | 3 | 0.68 | 0.79 | 5.3x | 46 / 71 | 77 | yes |
| Swift | 4.54 | 0.22 | 3.58 | 3.85 | 3 | 0.69 | 0.94 | 5.2x | 45 / 69 | 180 | yes |
| Zig | 40.63 | 0.06 | 3.65 | 3.73 | 3 | 0.69 | 0.78 | 5.3x | 26 / 51 | 583 | yes |
| Nim | 0.72 | 0.11 | 6.23 | 6.37 | 3 | 1.18 | 1.32 | 5.3x | 46 / 72 | 178 | yes |
| Lisp | 0.32 | 0.09 | 4.54 | 4.69 | 3 | 0.86 | 1.01 | 5.2x | 137 / 162 | 40966 | yes |
| Blood | 0.58 | 0.05 | 4.46 | 4.55 | 3 | 0.86 | 0.94 | 5.2x | 33 / 62 | 470 | yes |

### Build without optimisation (none)

| Language | Build s | Load s | 1T compute s | 1T wall s | 1T runs | 8T compute s | 8T wall s | 8T speed-up | Peak MB 1T / 8T | Binary KB | Output identical |
|---|---|---|---|---|---|---|---|---|---|---|---|
| V | 1.59 | 0.57 | 19.41 | 20.02 | 1 | 3.67 | 4.28 | 5.3x | 38 / 54 | 1855 | yes |
| Go | 1.21 | 0.34 | 19.05 | 19.42 | 1 | 3.44 | 3.82 | 5.5x | 29 / 48 | 2410 | yes |
| Rust | 0.80 | 0.63 | 39.11 | 39.77 | 1 | 8.03 | 8.70 | 4.9x | 29 / 59 | 1079 | yes |
| C | 0.28 | 0.18 | 17.60 | 17.81 | 1 | 3.20 | 3.41 | 5.5x | 26 / 51 | 54 | yes |
| Objective-C | 0.33 | 0.16 | 17.45 | 17.65 | 1 | 3.14 | 3.34 | 5.6x | 46 / 71 | 77 | yes |
| Swift | 5.76 | 2.51 | 539.20 | 541.74 | 1 | 111.15 | 113.69 | 4.9x | 45 / 70 | 289 | yes |
| Zig | 35.88 | 0.57 | 20.12 | 20.73 | 1 | 3.71 | 4.32 | 5.4x | 28 / 52 | 2346 | yes |
| Nim | 0.79 | 0.76 | 43.70 | 44.49 | 1 | 8.52 | 9.31 | 5.1x | 46 / 72 | 312 | yes |
| Lisp | 0.33 | 0.28 | 6.48 | 6.82 | 3 | 1.25 | 1.58 | 5.2x | 158 / 183 | 40966 | yes |
| Blood | 0.76 | 0.24 | 27.57 | 27.85 | 1 | 5.38 | 5.66 | 5.1x | 33 / 62 | 1349 | yes |

- Build: median of 3 clean builds on the build Mac. Load, compute, wall: medians on the bench Mac. Wall includes process start and exit.
- 1T, 8T: 1 and 8 threads. 1T was run once when it lasted 10 s or more in `none`, otherwise 3 times; 8T always 3 times.
- Peak MB: median of the maximum resident set size from `/usr/bin/time -l` (1 MB = 1,048,576 bytes). Binary KB: 1 KB = 1,000 bytes.
- Repeated compute times differ by less than 2% from slowest to fastest, except Blood light at 8 threads (0.857 to 0.886 s, 3%).

### Source size

| Language | Source lines | Test lines |
|---|---|---|
| V | 901 | 355 |
| Go | 896 | 447 |
| Rust | 1112 | 436 |
| C | 1391 | 447 |
| Objective-C | 1081 | 338 |
| Swift | 799 | 222 |
| Zig | 1118 | 371 |
| Nim | 742 | 320 |
| Lisp | 863 | 306 |
| Blood | 871 | 252 |

All lines count, comments and blank lines included. Build files and READMEs are left out. Rust and Zig keep unit tests inside the source files; they are
counted as tests here (for Zig, the `test` blocks and the `fn test...` helpers).

### Compilers and exact commands

| Language | Version | none | light |
|---|---|---|---|
| V | 0.5.3 f49c872 | `v -o bin/langbench-none .` (bundled TinyCC) | `v -cc clang -O1 -d build_label=light -o bin/langbench-light .` |
| Go | 1.23.6 | `go build -gcflags='all=-N -l' -ldflags='-X main.buildLabel=none' -o bin/langbench-none ./cmd/langbench` | `go build -o bin/langbench-light ./cmd/langbench` |
| Rust | 1.101.0 | `cargo build` (opt-level 0) | `cargo build --profile light` (release with opt-level 1) |
| C | Apple clang 21.0.0 | `make none`: `-O0 -std=c17 -ffp-contract=off -pthread` | `make light`: the same with `-O1` |
| Objective-C | Apple clang 21.0.0 | `make none`: `-O0 -std=c17 -fobjc-arc -fmodules -ffp-contract=off` | `make light`: the same with `-O1` |
| Swift | Apple Swift 6.4.2 | `swift build -c debug` (`-Onone`) | `swift build -c release` (`-O`, whole module) |
| Zig | 0.17.1 | `zig build -Dcpu=apple_m1 -Doptimize=debug --prefix zig-out/none` | `zig build -Dcpu=apple_m1 -Doptimize=safe --prefix zig-out/light` |
| Nim | 2.4.4 | `nim c --nimcache:build/cache/none -o:build/none/langbench src/langbench.nim` | the same for `light` with `-d:release`; `nim.cfg` sets clang `-O1` |
| Lisp | SBCL 2.6.11 | `sbcl --dynamic-space-size 16GB --script build.lisp none` (speed 0, safety 1, debug 1) | `... build.lisp light` (speed 1, safety 1) |
| Blood | 0.0.22 | `blood build langbench.main --dev -o bin/langbench-none` | `blood build langbench.light.main --opt 1 -o bin/langbench-light` |

C and Objective-C also have warning flags (see their Makefiles). Nim passes `-ffp-contract=off` too; V does with clang. `-Dcpu=apple_m1` was added to
the Zig commands of its README: by default Zig builds for the processor of the build Mac, which is newer than the bench Mac.

### Machines

| | Build Mac | Bench Mac |
|---|---|---|
| Machine | Apple M5, 10 cores, 16 GB, in use | MacBook Pro M1 (MacBookPro17,1), 4 fast + 4 slow cores, 8 GB, macOS 27.2 |
| Power | mains | mains, low power mode off, no thermal warning before or after |
| Load average (1, 5, 15 min) before | 4.14 5.88 11.77 | 1.93 1.79 1.72 (up 12:29) |
| Load average after | 8.11 6.67 10.29 | 9.42 9.55 6.68 (up 12:54; the bench's own 8-thread runs raise it) |
| Memory before | | 114 MB unused, 2,377 MB in the compressor, swap used 345.81 MB |
| Memory after | | 134 MB unused, 2,371 MB in the compressor, swap used 345.81 MB |

The bench Mac was not empty: its usual services (Candlesourcd, spokd, a waiting backtestd-lbsave, the desktop) stayed up, and macOS media
analysis used some CPU. Every 1-thread run still had a processor for at least 98% of its wall time, and swap did not grow.

### Is the comparison fair

The numeric and simulation sources of all ten were read side by side. **All do the same work**: seven indicator arrays recomputed for every unit, the
direct O(length) slope and channel loops, no cached indicator, one array per price field, one set of scratch arrays per worker, units handed out
one by one. No fast-math and no hidden optimisation flag was found. The differences that remain:

1. **Optimisation level.** Swift `-O`, Zig ReleaseSafe and Go's default are full optimised builds; C, Objective-C, V, Rust, Nim and Blood are at level 1.
   Swift's is the only light binary in which the search found vector multiplications and comparisons. At a higher level the others may gain; not measured.
2. **Safety checks.** C and Objective-C have no array bounds checks. V turns them off in the indicator and simulation loops
   (`@[direct_array_access]`), in both builds. The other seven keep bounds checks in both builds. Overflow checks: on in Swift, Zig, Nim and Blood; in Rust only
   in `none`.
3. **"None" does not mean the same thing.** SBCL always compiles to typed native code, so Lisp `none` is close to its light build. Rust, Nim, Zig and Swift
   add debug checks. V uses another C compiler (TinyCC).
4. **C** computes each regression weight inside the slope loop; the others read it from a small table. Slightly more work for C.
5. **Blood** scans the channel's highs and lows in two loops, the others in one. Its calling thread is one of the N workers.
6. **Rust** hands out units through a mutex, the others through an atomic counter: 1,008 times per run, negligible.
7. **Nim** copies the candles once inside the compute time (its author expects a few milliseconds; not measured).
8. **Objective-C** gives its worker threads a higher scheduling class (user-initiated). This could help it at 8 threads only.
9. **Garbage collection.** Go and V run with their default collector. Lisp was built with a 16 GB address space, so its collector is not expected to run
   during a run; its peak memory includes a 41 MB image.

### Other caveats

- **8 threads on the M1 are 4 fast and 4 slow cores.** A speed-up of 5 to 6 is what this machine gives, not a limit of the languages.
- **Build times are indicative.** They come from a Mac in use (load 4 to 8; media analysis was using two cores at the end). V, Go, Zig and Blood started from empty
  private caches, so their time can include their standard library; the others ship it compiled. With the caches kept, medians were Go 0.27 / 0.18 s
  (none / light), Zig 3.11 / 7.22 s, Blood 0.76 / 0.58 s; V with nothing changed 0.12 / 0.11 s. Go `none` is the median of 1.22, 0.27 and 0.21 s, because its cache
  was first filled by the light build. System-wide clang and Swift module caches were not emptied.
- **The binaries that ran come from the first build pass**, made just before the timed one. After the timed build, 13 of the 20 were identical, 5 differed in a few
  bytes with the same machine code, and V `none` and Zig `none` differed in code layout. Those two were run again from the timed build: V 19.75 / 3.67 s and Zig
  20.12 / 3.71 s of compute at 1 / 8 threads, the same as above within 2%. The V `none` size in the table is that of the timed build (1,855 KB; the one that ran
  has 1,760 KB).
- One untimed launch of each binary on a tiny grid came first, so that macOS's check of a new program is not in the times.
- The long `none` runs at 1 thread are single runs.
- One calculation on one processor. It says little about text handling, allocation or input/output, and the full grid (`step` 1) was not timed.
- Why Go and Nim are slower here was not investigated.
- Earlier timings in the implementation reports, made on a busy Mac, are not comparable and are not used.

Raw rows and logs: `out/bench/` (`runs.tsv`, `builds.tsv`, `builds-warm.tsv`, `run-machine.txt`, `build-machine.txt`, `clean-check.log`).

## Facts that limit fairness

**What differed between the agents**

1. **One agent per language, one run.** Nothing here shows how much the counts would change on a second run.
2. **The project instructions contain V rules.** `CLAUDE.md` and the memory index of Backtestd were attached to all agents. They cover compiling V, V style and V libraries. No other language gets such help, so V may have an advantage.
3. **The reference is a V program.** `expected/step1.txt` is byte-identical to the V output of the earlier run (`BenchLanguages-earlier-run/out/v-prod.txt`). The first agent removed language-specific references from the specification before the others started.
4. **Documentation differs.** V, Zig, Nim and Blood agents read local documentation or library sources. C and Objective-C agents fetched web pages, and Lisp's read part of the SBCL manual. No documentation command was found for Go, Rust and Swift.
5. **Machine load differs.** Load averages printed by the language agents went from 4.31 to 115.03. Lisp and Blood started later and partly ran with fewer neighbours.
6. **Strictness differs.** Objective-C's agent chose to turn warnings into errors; V and Nim hide C warnings. Error counts depend on these choices.
7. **The agents tested differently.** More verification runs give more attempts, without meaning more difficulty.

**What the agents looked at**

| Check in the logs | Finding |
|---|---|
| Another language's folder read by a language agent | None found |
| Names of other languages' output files seen | Go (call 4) and Nim (call 8) listed `out/`: names only, no content |
| `BenchLanguages-earlier-run` | Not mentioned in any language agent's log, nor in the specification agent's |
| Skills | No Skill call, and no project skill file read. Blood read the skill file shipped with its own toolchain, which is its documentation |
| Bench agents | Both read all language folders, as their task required |

## What cannot be concluded

- That one language is easier for an agent than another in general: one run each is not enough.
- That a language with no compiler error is safer: V and Zig had none, and each had a bug found only by running the program.
- That a longer wall time means more work: Swift's 28.2 minutes contain 3.4 minutes of model requests.
- What each program cost: no cost is logged.
- That the speed ranking holds for other work, other optimisation levels or other machines. The gaps among the first five are too small to rank them.

## Not checked, and the risk

- **Attempts were coded by hand** from the command logs, then compared with the error lines and match messages in those logs. A miscoded row is possible, mainly in calls with several chained commands.
- **Error causes** ("wrong value in the test", "bug in the program") come from the agents' messages and later edits, not from a new analysis.
- **Nothing was rebuilt or rerun.** Statements in `RESULTS.md` that are not tables of times and sizes (source lines, code review, machine state) were copied, not checked again.
- **Folder checks** rest on a text search of commands and outputs. A path built inside a script could be missed.

## Sources

- Agent logs: `~/.claude/projects/-Users-admin-CompilePlayGround-Backtestd/4224cd99-53c7-4a3a-9124-ad4e1729b639/subagents/workflows/`, folders `wf_fd34a624-ca9` and `wf_fa5d7d70-8ce`.
- Program results: `RESULTS.md`, `out/bench/runs.tsv`, `out/bench/builds.tsv`.
- Extraction: `jq`, `awk` and `bash` scripts in `/tmp/lb` (temporary).

## V redo (no custom parameters)

Run of 25 December 2026, 00:28 to 00:37 (UTC+7). All times, sizes and memory in this section come from this session, controls included.

**Why a redo.** The first V version did use custom parameters: `-cc clang -O1 -d build_label=light` for its light build, `#flag -ffp-contract=off` in the source, and
`@[direct_array_access]` on six functions, which removes the array bounds checks in the hot loops of **both** its builds. The project's rules forbid such compiler flags.
A new agent wrote V again from `SPEC.md`, in `v2/`, with V's two plain builds only.

**Result.** All 36 runs gave the expected file. Without the custom parameters V is much slower here: 1-thread compute is 72.3 s against 19.7 s for the unoptimised builds
(3.7 times), and 17.4 s against 3.67 s for the optimised ones (4.7 times), although `-prod` optimises more than the old `-O1`. The first version's rank (4th, within 2% of
the fastest) therefore depends on those parameters and does not describe plain V.

### Times on the bench Mac (M1), step 16

Medians of 3 runs, 1 and 8 threads; the range is for compute.

| Program | Build | Load s | 1T compute s (range) | 1T wall s | 8T compute s (range) | 8T wall s | Peak MB 1T / 8T | Output identical |
|---|---|---|---|---|---|---|---|---|
| Old V (`v/`) | none | 0.59 | 19.746 (19.378-19.757) | 20.37 | 3.662 (3.655-3.687) | 4.28 | 38.0 / 53.7 | 6 of 6 |
| Old V (`v/`) | light | 0.13 | 3.667 (3.599-3.670) | 3.83 | 0.691 (0.690-0.693) | 0.85 | 37.4 / 53.1 | 6 of 6 |
| **New V (`v2/`)** | default | 0.70 | 72.330 (71.633-72.356) | 73.07 | 13.321 (13.234-13.382) | 14.05 | 36.1 / 47.3 | 6 of 6 |
| **New V (`v2/`)** | prod | 0.17 | 17.402 (17.394-17.410) | 17.60 | 3.567 (3.524-3.599) | 3.77 | 35.2 / 48.9 | 6 of 6 |
| C (control) | light | 0.07 | 3.793 (3.788-3.794) | 3.88 | 0.720 (0.719-0.723) | 0.81 | 26.3 / 51.0 | 6 of 6 |
| Zig (control) | light | 0.06 | 3.646 (3.645-3.646) | 3.73 | 0.686 (0.685-0.686) | 0.78 | 26.5 / 50.9 | 6 of 6 |

The controls are the same files as in the first run (same SHA-256) and give the same medians within 2%, so the two sessions are comparable. Load is the 1-thread median.

### Builds, flags and safety checks

| Program | Build | Command | C compiler and level | Build s | Binary KB | Array bounds checks | Custom parameters |
|---|---|---|---|---|---|---|---|
| Old V | none | `v -o bin/langbench-none .` | bundled TinyCC, no optimisation | 1.60 | 1,760 | off in the hot loops | `@[direct_array_access]` (6 functions) |
| Old V | light | `v -cc clang -O1 -d build_label=light -o bin/langbench-light .` | clang `-O1` | 4.55 | 1,148 | off in the hot loops | the same, plus the flags shown and `#flag -ffp-contract=off` |
| New V | default | `v -o bin/langbench-default .` | bundled TinyCC, no optimisation | 1.55 | 1,768 | on everywhere | none |
| New V | prod | `v -prod -o bin/langbench-prod .` | clang `-O3`; `-flto` on the program's own C unit only (see the note below) | 6.40 | 280 | on everywhere | none |
| C | light | `make light` | clang `-O1` | 0.32 | 37 | the language has none | |
| Zig | light | `zig build -Dcpu=apple_m1 -Doptimize=safe` | ReleaseSafe | 39.21 | 583 | on | |

- **`-prod` is not a light level.** It is V's full optimised build (`-O3`, with link-time optimisation requested), one of its two standard modes. It belongs beside Swift `-O` or Zig
  ReleaseSafe, not beside the `-O1` builds.
- **Correction on link-time optimisation:** V chose `-flto` for the program's own C unit only. In V 0.5.3 the cached builtin modules are built without `-flto`, so nothing in them is inlined into the program.
- **New V source:** no `unsafe`, no `#flag`; the only attribute is `@[heap]`, on the job shared by the threads. 925 source lines and 243 test lines (old V: 901 and 355).
- **Fused multiply-add:** none. `otool -tv` finds no scalar or vector fused instruction anywhere in the `prod` binary, so none in the program's own functions.
  The old light binary has 7, all in V's `math` library.
- **Likely cause of the gap:** each `array[i]` read calls the checked function `array.get`. It is still a separate function, and still called from the hot code, in the `prod`
  binary. A sample taken by the V agent on the M5, of a trial `prod` build with the same indexing, had about 85% of its samples there. How much of the gap comes from the
  checks, from the calls and from other differences between the two programs was not measured.
- **Added later:** because `array.get` lives in a builtin module built without `-flto`, the cost is mainly the call that is not inlined, not only the bounds check. With the fixed compiler the same plain `-prod` gives 4.69 s (see "Later results").
- **Build times:** median of 3 clean builds on the M5, in use (load 4.4 to 8.7), all with emptied compiler caches.
- **Binary KB** is the file that was timed. Clean rebuilds of old `light`, new `prod` and C gave the same files. Old `none`, new `default` and Zig differed; their rebuilt sizes are
  1,855, 1,883 and 583 KB. The rebuilt new `default` was run once at each thread count: 72.325 and 13.377 s, identical output.

### The new V agent

Same model and effort as the ten others (`claude-opus-5-6`, medium). Counted with the same rules and scripts as above.

| Agent | Tries | Attempts | Failed | Builds (failed) | Tests (failed) | Verification runs (failed) | Compiler errors | Test failures | Mismatches | First identical output: try (attempt) |
|---|---|---|---|---|---|---|---|---|---|---|
| Old V | 4 | 17 | 2 | 5 (0) | 3 (2) | 9 (0) | 0 | 2 | 0 | 2 (7) |
| New V | 7 | 21 | 1 | 9 (0) | 2 (1) | 10 (0) | 0 | 1 | 0 | 2 (3) |

| Try | Call | Time (UTC) | What was run | Result |
|---|---|---|---|---|
| 1 | 13 | 17:20:57 | build default, prod | ok |
| 2 | 14 | 17:21:04 | verify: default and prod, 10 and 1 threads, step 16; prod 10 threads, step 1 | 5 of 5 identical |
| 3 | 15 | 17:23:05 | build prod to C, to read the generated code | ok |
| 4 | 17 | 17:23:29 | build prod, default of a trial variant in `/tmp` (direct indexing instead of a slice per bar) | ok |
| 5 | 19 | 17:25:14 | `v test .`; then build default, prod | test failed: `assert trades > 0` (synthetic test candles gave no trade); builds ok |
| 6 | 20 | 17:25:24 | `v test .` | ok, 3 of 3 files |
| 7 | 21 | 17:25:34 | build default, prod (from cache); the same 5 verification runs | ok, 5 of 5 identical |

| Agent | Start to end (UTC) | Wall time (min) | Of which model requests (min) | Model requests | Tool calls | Failed tool calls | Input | Output | Of which thinking | Cache read | Cache write |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Old V | 15:52:03 to 16:05:00 | 13.0 | 3.6 | 10 | 13 | 0 | 20 | 29,595 | 5,398 | 649,310 | 104,533 |
| New V | 17:18:44 to 17:27:48 | 9.1 | 3.7 | 15 | 22 (Bash 18, Read 3, StructuredOutput 1) | 0 | 30 | 29,417 | 4,490 | 1,721,109 | 163,644 |

The old V rows are copied from the tables above. Not counted, as for the others: `v fmt`, `v vet`, and the untested timing runs of try 4.

### What limits this comparison

- **This V agent had help the other languages did not get.** It was told to read three V guides of the Backtestd project (`vlang/SKILL.md`, `vlang/builtin.md`, `V-MEMORY-4.md`). Its effort
  figures are not comparable with those of the ten fair-run agents.
- **It also had stricter rules:** no custom flag, no `unsafe`, no attribute that removes checks. The other languages were not re-run under such rules.
- **It ran nearly alone;** the old V agent shared the Mac with up to seven others, which affects wall time.
- **The bench Mac was not empty:** macOS media analysis used about one core (78% before, 123% after), as in the first run. Mains power, low power mode off, no thermal warning, swap unchanged
  (337.81 MB); load 1.59 before and 5.71 after. Before the runs `freemem --bench` stopped one process there, StocksWidget; it was not restarted.
- **Not done:** step 1 on the M1; `-prod` of the old V source; any test that isolates the bounds checks.

Rows, logs and the script (`bench.sh` with a fixed list of programs and 3 runs everywhere): `out/bench-v2/`. On the bench Mac: `~/BenchLanguages/v2-redo/`.

## Sweat

Run of 25 December 2026, 00:42 to 00:47 (UTC+7), Sweat 1.2.4 (macOS arm64 SDK). All times, sizes and memory of the "Times" and "Claims" parts come from this session, controls included.

**Result.** All 24 runs gave the expected file. Sweat needs 24.7 s of compute on 1 thread, 6.5 times C and 6.8 times Zig in the same session. That is slower than the light build of all ten
other languages (3.6 to 7.9 s in the first run) and than several of their builds without optimisation (C 17.6 s, V 19.4 s, Zig 20.1 s).

**`none` and `light` are the same binary** (same SHA-256, `3f32af80...`). In this release `sweat build` already optimises, and `--release` selects the mode that is already the default. Only
`--no-opt` turns optimisation off; it was not used, because no custom parameters are allowed. So there is no unoptimised Sweat row, and any difference between the two rows below is noise.

### Times on the bench Mac (M1), step 16

Medians of 3 runs, 1 and 8 threads; the range is for compute.

| Program | Build | Load s | 1T compute s (range) | 1T wall s | 8T compute s (range) | 8T wall s | 8T speed-up | Peak MB 1T / 8T | Output identical |
|---|---|---|---|---|---|---|---|---|---|
| **Sweat** | none | 0.14 | 24.670 (24.307-24.721) | 24.83 | 4.673 (4.672-4.679) | 4.83 | 5.3x | 28.1 / 53.0 | 6 of 6 |
| **Sweat** | light (same binary) | 0.14 | 24.711 (24.511-24.727) | 24.87 | 4.667 (4.663-4.721) | 4.83 | 5.3x | 28.1 / 52.9 | 6 of 6 |
| C (control) | light | 0.07 | 3.790 (3.764-3.793) | 3.88 | 0.720 (0.718-0.723) | 0.81 | 5.3x | 26.3 / 51.0 | 6 of 6 |
| Zig (control) | light | 0.06 | 3.645 (3.619-3.648) | 3.73 | 0.688 (0.685-0.695) | 0.77 | 5.3x | 26.5 / 50.9 | 6 of 6 |

The controls are the same files as in the first run and give the same medians within 1%, so the sessions are comparable.

| Build | Command | Build s, median of 3 (range) | Binary KB |
|---|---|---|---|
| none | `sweat build <project> -o <project>/bin/backtest-none` | 0.060 (0.060-0.084) | 208 |
| light | `sweat build <project> --release -o <project>/bin/backtest-light` | 0.062 (0.061-0.065) | 208 |
| C light (control) | `make light` | 0.340 (0.338-0.340) | 37 |
| Zig light (control) | `zig build -Dcpu=apple_m1 -Doptimize=safe` | 39.15 (38.75-39.38) | 583 |

- **Builds:** on the M5, in use (load 3 to 7), with the product and the project's `.sweat` cache removed each time. Sweat's builds were the fastest measured in this benchmark at that date (Grace, added on 1 January 2027, is lower). The six builds gave the
  same file.
- **The path of the project is in the binary:** a copy built in another folder has the same size and another hash.
- **Same work:** direct slope and channel loops, no cached indicator. Bounds and overflow checks stay on, `unsafe` is forbidden in `sweat.json`, and there is no fused multiply-add in the binary.
- **Why it is slow** was not measured. The agent's reading of the machine code is that the hot loops reload values from the stack and check bounds at each access.
- **Source:** 798 source lines and 135 test lines (inline `test` blocks).

### The publisher's claims

The source snapshot `sweat-1.2.4-source.tar.gz` was checked first: SHA-256 `d860b140...` matches the release's manifest, and `ssh-keygen -Y verify` accepts the manifest's signature
(key `SHA256:PpMDRPTL...`). The key comes from the publisher too.

| Claim | Verdict | What was found |
|---|---|---|
| 840-byte hello binary | **Confirmed, for Linux x86-64 only** | 840 bytes with `--release --strip --target x86_64-linux`, 792 bytes for Linux arm64, as documented. **On this Mac: 83,184 bytes** (86,112 without `--strip`). The Linux files were built, not run |
| `make bench-rust`: faster than `rustc -O` on all six kernels | **Not run as published; not confirmed on Apple Silicon** | The target is a Python script (not allowed here), and by default it starts from a Linux compiler. Its kernels were taken out unchanged and run by hand, see below |
| Self-hosting: stage 2 = stage 3 | **Confirmed on this Mac** | `make bootstrap SWEAT_SEED=<SDK sweat>`: stages 1, 2 and 3 all have SHA-256 `7739f77d...`, in 15 s. The default route, from the archived Linux x86-64 compiler, could not be run; only its two checksums were checked, and they match |
| Standard library: 64 modules, 5,234 symbols | **Confirmed as a list; not all of it on macOS** | The SDK's `llms.txt` is identical to the website's, and its dictionary has 64 modules whose counts add up to 5,234. Every module is known to the compiler. See below |

**The six Rust kernels, on the M1.** Median of 5 interleaved runs, in ms, built with the script's own options (Sweat default, `rustc -O`, rustc 1.101.0). Sweat was the stage 2 compiler built above. All checksums agree.

| Kernel | Sweat | rustc -O | Sweat against Rust | Published (AMD Ryzen, Linux) |
|---|---|---|---|---|
| Dot product, as published | 5.99 | 77.40 | 12.9x faster, **not a valid comparison** | 1.97x faster |
| Dot product, one input changed at each pass | 100.04 | 77.45 | 1.29x slower | |
| SAXPY | 33.63 | 33.44 | equal | 1.48x faster |
| Prime sieve | 54.79 | 16.12 | 3.40x slower | 2.43x faster |
| Vec3 methods | 21.46 | 19.98 | 1.07x slower | 2.53x faster |
| 16 MB string equality | 21.58 | 22.10 | 1.02x faster | 1.12x faster |
| 100,000 messages | 0.91 | 11.83 | 13x faster | 13.74x faster |

- **Dot product:** the kernel is called 20 times with the same arguments. On this Mac Sweat's time does not grow with the number of passes (4 to 6 ms for 1, 2, 20 and 200 passes on the M5), so it computes the
  result once. The Rust version has `black_box` to prevent exactly that. Whether this also happens on Linux x86-64 was not tested.
- **Messages:** the Rust version uses four operating-system threads. The Sweat version uses its language's own tasks (documented for Linux as cooperative, on one scheduler thread), a different mechanism.
- **Compile time and size** (M5): six-kernel program 34 ms against 214 ms, and 100 KB against 429 KB; hello 31 ms against 86 ms, and 83 KB against 343 KB. The direction of these claims holds, the published ratios do not.
- The published figures are for x86-64 and, by the README's own words, older than version 1.1.7. This Mac cannot confirm or refute them.

**Standard library.** Each module's documented top-level names (2,602, methods left out) were imported in a small program and built.

| Target | Modules with every name | Names missing | Where |
|---|---|---|---|
| macOS arm64 | 57 of 64 | 58 | `proc` 15, `sandbox` 13, `fs` 12, `os` 6, `rt` 6, `time` 4, `io` 2 |
| Linux x86-64 and arm64 | 62 of 64 | 9 | `rt` 6 (WebAssembly only), `proc` 3 |

Most of the names missing on macOS are Linux functions, and `llms.txt` marks part of them so. An import shows that a name exists, not that the function works: a module such as `std.wayland` or `std.kms` imports on macOS
although it is made for Linux. Only one function was run (`sha256_hex`, right answer).

### The Sweat agent

Same model and effort as the ten others (`claude-opus-5-6`, medium), counted with the same rules.

| Tries | Attempts | Failed | Builds and checks (failed) | Tests (failed) | Verification runs (failed) | Compiler errors | Test failures | Mismatches | First clean build of both: try (attempt) | First identical output: try (attempt) |
|---|---|---|---|---|---|---|---|---|---|---|
| 7 | 21 | 2 | 10 (1) | 3 (1) | 8 (0) | 1 | 1 | 0 | 3 (4) | 3 (6) |

| Try | Call | Time (UTC) | What was run | Result |
|---|---|---|---|---|
| 1 | 22 | 17:35:52 | build none | **failed**, 1 error: E0008 "unknown numeric suffix" (Sweat has no exponent literals such as `2.5e-7`) |
| 2 | 23 | 17:35:55 | build none | ok |
| 3 | 24 | 17:35:59 | build none, light; `sweat test`; verify none, 10 threads, step 16 | **1 test of 20 failed** (its synthetic prices gave no trade); output identical |
| 4 | 25 | 17:36:16 | `sweat test`; build light; verify light, 1 thread | ok, identical, compute 18.7 s |
| 5 | 26 | 17:36:48 | build light after the loop change; verify light, 1 thread (timed twice) | ok, identical, compute 16.0 s |
| 6 | 27 | 17:37:36 | `sweat check`; `sweat test`; build none, light; 5 verification runs, one of them step 1 | ok, 5 of 5 identical |
| 7 | 28 | 17:39:03 | build light with an empty cache | ok, same hash |

| Start to end (UTC) | Wall time (min) | Of which model requests (min) | Model requests | Tool calls | Failed tool calls | Input | Output | Of which thinking | Cache read | Cache write |
|---|---|---|---|---|---|---|---|---|---|---|
| 17:32:47 to 17:39:23 | 6.6 | 3.9 | 16 | 29 (Bash 28, StructuredOutput 1) | 2 | 32 | 32,596 | 4,263 | 1,987,092 | 195,889 |

**The agent tuned two loops by hand.** After reading the generated machine code, it moved the inner loops of the slope and of the channel into small functions: 18.7 s became 16.0 s at 1 thread on the M5 (15% less,
one run against two, load not controlled). The algorithm is the same. This is a step for speed that the other agents were not asked to take, so Sweat's times are those of a tuned program.

### What limits this comparison

- **The bench Mac was not empty:** macOS media analysis used about a quarter of a core before and 1.2 cores after, as in the other sessions. Mains power, low power mode off, no thermal warning, swap unchanged (337.81 MB); load 1.75
  before and 8.04 after (the bench's own runs raise it). `freemem --bench` was only run as a dry run, because it would have stopped StocksWidget, a process that is not the bench's.
- **The agent ran without the nine neighbours** of the fair run, which affects its wall time. It also read the SDK's documentation and parts of the compiler's source.
- **Not done:** a `--no-opt` build of the backtest, step 1 on the M1, any Linux binary run, `make bench-rust` itself, the bootstrap from the archived compiler. The Sweat MCP server was never started.

Rows, logs and scripts: `out/bench-sweat/` (claims in `claims/`). On the bench Mac: `~/BenchLanguages/sweat-run/`.

## Six languages added (30 December 2026)

Gleam, Elixir, OCaml, MoonBit, TypeScript and Python: one agent each, started together at 06:21 UTC and run in parallel on the M5 (load up to about 57).
Program times are in [RESULTS.md](RESULTS.md#six-languages-added-30-december-2026).

**Conditions.** The prompt is the template of the fair run (`bench-languages-fair` script of `wf_fd34a624-ca9`) with one row per language: toolchain path, builds,
two official documentation pages, the same rules, do-nots and checklist. Changes: the agents ended with four labelled lines instead of a structured answer;
the Python agent was allowed Python; the TypeScript agent was allowed `npm install` of `typescript` and `@types/node`. Effort medium.

**The model differs.** These agents ran on **claude-opus-5-5**, as logged in every message, not claude-opus-5-6: the tool that started them offered no way to choose
that model. Their figures are measured the same way as the first run's, but they are not a like-for-like comparison with it.

**Isolation.** No command of any of the six reads another language's folder. Like Go and Nim in the first run, they listed the project root and `out/`, so saw other
names. They ran in the BenchLanguages project, whose memory file was attached (the first run's agents had the Backtestd one).

**How it was measured.** Tokens, requests, tool calls, model and wall time come from each agent's log with the same extraction as the first run (re-run on the first
run's logs, it gives the same figures for all ten languages). Tool calls here exclude the final answer, which was a tool call (StructuredOutput) in the first run.
Attempts were coded from the command logs with the rules above ("How things are counted"), one coder per log.

| Language | Wall min | Model min | Requests | Tool calls | Failed tool calls | Output tokens | Of which thinking | Cache read | Cache write |
|---|---|---|---|---|---|---|---|---|---|
| Gleam | 22.1 | 5.1 | 31 | 30 | 1 | 47,187 | 16,074 | 1,878,772 | 155,714 |
| Elixir | 13.8 | 3.8 | 25 | 25 | 0 | 32,312 | 11,271 | 1,294,305 | 66,618 |
| OCaml | 6.4 | 3.4 | 16 | 15 | 0 | 27,822 | 10,500 | 802,334 | 58,418 |
| MoonBit | 11.5 | 7.7 | 66 | 65 | 7 | 54,048 | 20,143 | 7,219,963 | 162,954 |
| TypeScript | 4.0 | 2.7 | 14 | 13 | 0 | 22,444 | 4,075 | 588,660 | 51,804 |
| Python | 14.0 | 1.9 | 12 | 12 | 0 | 16,988 | 3,907 | 550,993 | 51,383 |

| Language | Tries | Attempts | Failed | Build and check (failed) | Tests (failed) | Verification runs (failed) | Compiler and build errors | Warnings | Test failures | Mismatches | First clean build: try (attempt) | First passing tests: try | First identical output: try (attempt) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Gleam | 12 | 17 | 2 | 8 (1) | 2 (0) | 7 (1) | 4 | 0 | 0 | 0 | 9 (10) | 3 | 6 (6) |
| Elixir | 7 | 11 | 0 | 5 (0) | 1 (0) | 5 (0) | 0 | 1 | 0 | 0 | 4 (5) | 3 | 2 (3) |
| OCaml | 9 | 19 | 2 | 7 (1) | 5 (1) | 7 (0) | 2 | 0 | 0 | 0 | 7 (13) | 2 | 3 (5) |
| MoonBit | 17 | 31 | 8 | 16 (6) | 5 (2) | 10 (0) | 26 | 51 | 1 | 0 | 8 (12) | 14 | 9 (13) |
| TypeScript | 3 | 8 | 0 | 2 (0) | 1 (0) | 5 (0) | 0 | 0 | 0 | 0 | 1 (2) | 1 | 2 (4) |
| Python | 4 | 6 | 0 | 1 (0) | 1 (0) | 4 (0) | 0 | 0 | 0 | 0 | 3 (3) | 2 | 1 (1) |

- **No program ever gave a wrong output.** Gleam's try 4 wrote an identical file, then crashed on the return value of `file:write_file`; it is counted as failed, and its first identical output is counted at try 6.
- **Where the errors were.** Gleam 4: `list.range` no longer exists in gleam_stdlib, and a removed test library. OCaml 2: one dune project error, seen by build and test.
  MoonBit 26: a missing `main`, FFI annotations, a `#cfg(debug)` that does not exist, package layout, and 11 in test code (removed `try?` syntax, a float literal).
  MoonBit's 51 warnings are mostly deprecated syntax. Elixir's warning: a missing pin operator.
- **MoonBit's first clean build** is try 4 if one entry program counts; try 8 is the first with the separate `none` and `light` programs it delivered.
- **Python** has no build: its one "build" is a `compileall` check. Its agent ran step 16 only and skipped step 1 (estimated 48 minutes).
- **Logs cut by the extractor** (long source files written in the same command as a build) hide a few command lines in Gleam, Elixir, OCaml, TypeScript and Python;
  the outputs show what ran, and no error count depends on them.
- Each language has one agent and one run, so these counts describe this run, not the languages.

Logs: `~/.claude/projects/-Users-admin-CompilePlayGround-BenchLanguages/0c3025d5-636e-4dde-a0bb-a18b0ed0a0a5/subagents/`; extraction scripts in `/tmp/lb6` (temporary).

## Grace (added 1 January 2027)

One agent, claude-opus-5-6, effort medium, alone, with the same rules and prompt template as the first ten. It had the documentation only and read no other implementation.
Program times are in [RESULTS.md](RESULTS.md#grace-added-1-january-2027).

| Wall min | Model min | Requests | Tool calls | Failed tool calls | Output tokens | Of which thinking | Cache read | Cache write |
|---|---|---|---|---|---|---|---|---|
| 12.6 | 5.7 | 27 | 43 | 3 | 42,460 | 9,920 | 4,593,841 | 232,037 |

| Tries | Attempts | Failed | Compiler errors | First identical output: try |
|---|---|---|---|---|
| 13 | 82 | 7 | 9 | 4 |

Compiler errors and attempts depend on coding choices: 24 of the attempts are a test loop run file by file, and diagnostic probes, excluded from the counts, held 35 more compiler errors.
One agent and one run, so these counts describe this run, not the language.
