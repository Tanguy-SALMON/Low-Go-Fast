# Results

One trading backtest ([SPEC.md](SPEC.md)), written in 20 languages, run on the same Apple M1.
**Lower is faster.** Every program produced exactly the expected output.
All the detail (every measurement, commands, machines, caveats) is in [RESULTS-DETAILS.md](RESULTS-DETAILS.md).

## Should I stay on V?

**Short answer: yes for speed, but only on V master, and with care for correctness.** Speed is not a reason to leave V; its bugs might be.

| Question | Answer | Evidence |
|---|---|---|
| Is V fast enough? | **Yes.** 4.69 s, 33% behind the fastest, in the same group as Rust, Blood and Lisp; 1.7x faster than Go. | ranking below |
| Would another language be much faster? | **Not much.** The best (Odin, Swift, Zig) save about 1.2 s out of 4.7 s; optimised Rust saves 1.2 s. | ranking, settings |
| Is the released V safe to use? | **Not for speed.** V 0.5.3 `-prod` is 3.7x slower (17.40 s) because of a compiler bug; fixed on master only. | [V-ISSUES.md](V-ISSUES.md) |
| Is V's output trustworthy? | **Mostly, with known traps.** 6 bugs found; the worst silently reads wrong memory when a struct has a one-letter name (`T`, `S`). | [V-ISSUES.md](V-ISSUES.md) |
| Is V pleasant to write? | **Yes.** 901 lines, among the shortest (Swift 799, Nim 742; Rust 1,112, C 1,391). | size table |
| Build time? | **Slower than most:** 4.68 s, like Swift; C, Rust and Go build in under 1.5 s. | size table |

**What to do if you stay:** build from V master with plain `-prod`, avoid one-letter struct names, and report the bugs drafted in
[V-ISSUES.md](V-ISSUES.md) (none has been posted yet).
**When to leave:** if you need a stable release you can trust without tracking master, Rust is the closest choice: similar speed
(4.01 s, or 3.48 s optimised), a stable compiler, and longer code (1,112 lines).

## Ranking

Seconds to compute 1,008 strategy tests, with the normal optimised build of each language.

| Rank | Language | 1 thread | 8 threads | vs fastest |
|---|---|---|---|---|
| 1 | Odin | 3.53 | 0.66 | 1.00x |
| 2 | Swift | 3.59 | 0.69 | 1.01x |
| 3 | Objective-C | 3.65 | 0.68 | 1.03x |
| 3 | Zig | 3.65 | 0.69 | 1.03x |
| 5 | C | 3.79 | 0.72 | 1.07x |
| 6 | Rust | 4.01 | 0.77 | 1.14x |
| – | Rust · tuned ¹ | 3.48 | 0.67 | 0.98x |
| 7 | MoonBit ² | 4.09 | 0.80 | 1.16x |
| 8 | Blood | 4.46 | 0.86 | 1.26x |
| 9 | Lisp | 4.54 | 0.86 | 1.28x |
| 10 | V | 4.69 | 0.88 | 1.33x |
| 11 | Nim | 6.23 | 1.18 | 1.76x |
| 12 | Go | 7.93 | 1.36 | 2.24x |
| 13 | OCaml ² | 10.00 | 1.80 | 2.83x |
| 14 | Grace ³ | 10.49 | 1.75 | 2.97x |
| 15 | TypeScript ² | 10.55 | 2.06 | 2.99x |
| 16 | Sweat | 24.71 | 4.67 | 6.99x |
| 17 | Elixir ² | 66.73 | 16.59 | 18.9x |
| 18 | Gleam ² | 86.94 | 19.95 | 24.6x |
| 19 | Python ² | 185.94 | 186.57 | 52.6x |
| 20 | Kujo | 3399 | 899 | 962x |

¹ The same Rust code built with the blog's settings (opt-level 3, incremental profile), from another session, so not ranked. Plain Rust stays at rank 6.
² Added on 30 December 2026, in a session of their own with a C control (C: 3.84 s and 0.72 s there, 3.79 s and 0.72 s in the first run). See "Six languages added" below.
³ Added on 1 January 2027, production build (`grace build --release`), with its own C `-O3` control (3.57 s and 0.67 s). See "Grace added" below.

## Grace added (1 January 2027)

[Grace](https://github.com/egoist/grace) 0.5.6, a very new language, code in [grace/](grace/README.md). Apple M1, step 16, median of 3 runs, outputs identical to `expected/`, C `-O3` control in the same session 3.57 s and 0.67 s.

| Build | 1 thread | 8 threads |
|---|---|---|
| `grace build --release` (ranked) | 10.493 | 1.753 |
| `grace build` (default, debug view) | 12.187 | 2.182 |

Peak memory 31 MB at 1 thread, binary 84 KB, 887 source lines and 154 test lines. Clean build 0.03 s on the M5 with `GRACE_NO_CACHE=1` (0.04 s on the M1). Two compiler bugs and one documentation mismatch: [grace/bugs/](grace/bugs/). Not done: plugin and reload tests, other build settings.

## rustc-brr (1 January 2027, not ranked)

Rust built with the patched compiler [rustc-brr](https://github.com/eisbaw/rustc-brr) and Cranelift, on macOS: 39.81 s on 1 thread, 7.47 s on 8 (official release in the same run: 3.55 and 0.67). Builds after an edit are much faster on a large project. Details, and what its announced speed-ups give here: [rust-brr/](rust-brr/README.md).

## Production and debug builds (30 December 2026)

The site ranks the production build of every language: the strongest optimisation that keeps its safety checks. The table above is the first ranking, with light levels for some languages.
Measured again on the M1, 3 rounds, output identical, with a C control at 3.79 s as in the first run. Median compute seconds, 1 and 8 threads:

| Build | 1 thread | 8 threads |
|---|---|---|
| Objective-C `-O3` | 3.37 | 0.62 |
| Rust release (opt-level 3) | 3.54 | 0.67 |
| C `-O3` | 3.62 | 0.68 |
| Blood `--opt 3` | 4.11 | 0.77 |
| Nim `-d:release`, clang `-O3` | 4.42 | 0.82 |
| Lisp `(speed 3) (safety 1)` | 4.54 | 0.86 |
| OCaml dune dev (debug view) | 9.93 | 1.79 |
| MoonBit `--debug` (debug view) | 17.06 | 3.10 |

Size, memory and build time of the builds that changed (30 December 2026). Memory: peak at 1 thread on the M1, 3 runs, output identical. Build: median of 3 clean builds on the M5.

| Language | Binary KB | Memory MB | Build s |
|---|---|---|---|
| C | 53 | 26 | 0.45 |
| Objective-C | 77 | 46 | 0.38 |
| Rust | 572 | 29 | 0.78 |
| Blood | 519 | 33 | 0.69 |
| Nim | 178 | 47 | 0.96 |
| Lisp | 41032 | 137 | 0.41 |
| V (`-prod`, current code) | 247 | 32 | 2.86 |

The other languages' production build did not change. The table "Size, memory and build time" below shows the earlier builds.

## What to take away

- **Places 1 to 4 are a tie.** Odin, Swift, Objective-C and Zig are within 3% of each other; Odin was measured in a later session, so its first place is not a real lead.
- **C, Rust, Blood, Lisp and V follow closely**, 7% to 33% behind.
- **MoonBit lands among them**: 4.09 s, 1.07x the C control of its session. Its threads come from a small C file of the program, as its library has none.
- **Nim and Go are about 2x slower**, Grace, OCaml and TypeScript about 3x; Sweat about 7x; Elixir and Gleam, on the Erlang VM, about 19x and 25x; Python about 53x; Kujo, an interpreter, about 960x.
- **Python gains nothing from 8 threads** (186.6 s against 185.9 s): the default CPython build has a global interpreter lock.
- **The build setting matters as much as the language** for some: see the next section.
- **Using all 8 cores gives about 5x**, for every compiled language (the M1 has 4 fast and 4 slow cores).

## Other build settings

Tried on 28 to 30 December 2026, same source code. Not ranked: the other languages did not get the same chance.

| Language | Setting | 1 thread | Change | Worth it? |
|---|---|---|---|---|
| Rust | opt-level 3 (`release`) instead of 1 | 3.48 | **12% faster** | yes |
| Swift | `-Ounchecked` | 3.37 | 4% faster | no: removes safety checks |
| Swift | exclusivity off, cross-module, LTO | 3.52 to 3.58 | none, or slower | no |
| Go | no bounds checks, Go 1.26, PGO | 7.74 to 7.79 | under 1% | no |
| Sweat | `--fast-math` | 24.38 | about 1% | no |
| Odin | `-o:minimal`, its default, instead of `-o:speed` | 32.16 | 9x slower | no: always build with `-o:speed` |
| Odin | `-o:aggressive` | 3.49 | 1% faster | no real gain |
| Odin | `-o:aggressive -no-bounds-check` | 3.40 | 4% faster | no: removes safety checks |
| V | no option (default build, bundled TinyCC) instead of `-prod` | 61.59 | 13x slower | no: always build with `-prod` |
| Kujo | code merged into one file | 922 | **3.7x faster** | yes, still last |

Rust's incremental setting does not change run speed, but cuts a rebuild after a one-line change from 0.86 s to 0.31 s
(see [rust/COMPILER.md](rust/COMPILER.md)). Lisp `(speed 3)` and opt-level 3 for C, Objective-C, Nim and Blood were measured later: see "Production and debug builds".

## Second attempts

| Program | 1 thread | Note |
|---|---|---|
| Blood, rewritten with vector instructions | 1.19 | fastest of all, but no other language used vectors |
| the same without vectors | 3.15 | the fair comparison: would rank first (other session) |
| Sweat with a patched compiler | 7.36 | not an official release |
| Kujo, second version ([kujo-v2/](kujo-v2/README.md)), `--jit` (experimental) | 103.6 | 23.1 s on 8 threads; 33x faster than the ranked 3399 s, but 9x faster than the first version merged into one file (922 s); loops tiled by hand; not ranked |
| V before a compiler fix (0.5.3 `-prod`) | 17.40 | fixed on V master: 4.69, the ranked figure |

## Without optimisation

Debug builds, 1 thread: the order changes completely.

| Lisp | Objective-C | C | Go | V | Zig | Blood | Rust | Nim | Swift |
|---|---|---|---|---|---|---|---|---|---|
| 6.5 | 17.5 | 17.6 | 19.1 | 19.4 | 20.1 | 27.6 | 39.1 | 43.7 | 539 |

## Size, memory and build time

Optimised build. Build time is a clean build on a busy Mac, so only a rough guide.

| Language | Source lines | Binary KB | Memory MB (1 thread) | Build s |
|---|---|---|---|---|
| Swift | 799 | 180 | 45 | 4.54 |
| Objective-C | 1081 | 77 | 46 | 0.33 |
| Zig | 1118 | 583 | 26 | 40.63 |
| C | 1391 | 37 | 26 | 0.32 |
| Rust | 1112 | 585 | 29 | 0.53 |
| Blood | 871 | 470 | 33 | 0.58 |
| Lisp | 863 | 40966 | 137 | 0.32 |
| V ¹ | 901 | 1148 | 37 | 4.68 |
| Nim | 742 | 178 | 46 | 0.72 |
| Go | 896 | 2439 | 28 | 1.47 |
| Kujo | n/a | n/a | 886 | n/a |
| Sweat | 798 | 208 | 28 | 0.06 |
| Odin | 598 | 406 | 28 | 2.21 |
| MoonBit | 995 | 704 | 25 | 3.80 |
| OCaml | 545 | 1476 | 47 | 0.54 |
| TypeScript | 676 | n/a | 153 | 0.15 |
| Elixir | 735 | n/a | 715 | 0.85 |
| Gleam | 1249 | n/a | 683 | 0.48 |
| Python | 482 | n/a | 113 | n/a |
| Grace | 887 | 84 | 31 | 0.03 |

¹ From V's first, custom build. Gleam, Elixir, TypeScript and Python make no single binary (n/a): they run on the Erlang VM, Node.js and CPython. Python has no build step.

## Is it fair?

- **Same work everywhere.** The code of all languages was compared side by side; none caches results or uses fast-math.
- **Optimisation levels differ.** Odin, Swift, Zig, Go and V use their full optimiser; C, Objective-C, Rust, Nim, Blood and Lisp a light one in this first table; the production builds above use the full one.
- **Safety checks differ.** C and Objective-C do not check array bounds; the others do.
- **Separate sessions.** Results come from runs between 24 December 2026 and 1 January 2027, each with a C control. Raw figures: `results.json`.
- **The six added languages were written by another model** (claude-opus-5-5 instead of claude-opus-5-6), with the same prompt: their agent figures are not strictly comparable.

The full list of differences and caveats is in [RESULTS-DETAILS.md](RESULTS-DETAILS.md#is-the-comparison-fair).

## Six languages added (30 December 2026)

Gleam, Elixir, OCaml, MoonBit, TypeScript and Python, each written from `SPEC.md` by one agent, then timed on the M1 in one session with a C control.
Release build of each, the one its documentation recommends; nothing else was tried. All 42 runs gave the expected file, byte for byte.

| Language | Version | Build | 1 thread | 8 threads | Memory MB 1T / 8T | Binary KB | Build s | Lines (tests) |
|---|---|---|---|---|---|---|---|---|
| C (control) | Apple clang 21.0.0 | `make light` (-O1) | 3.839 | 0.722 | 26 / 51 | 37 | 0.41 | 1391 (447) |
| MoonBit | moonc v1.0.0-rc3 | `moon build --target native --release` | 4.089 | 0.803 | 25 / 163 | 704 | 3.80 | 995 (183) |
| OCaml | 5.5.2, no flambda | `dune build --profile release` | 10.001 | 1.796 | 47 / 89 | 1476 | 0.54 | 545 (101) |
| TypeScript | 7.1.2 on Node.js 26.15.1 | `tsc`, then `node` with no flags | 10.549 | 2.060 | 153 / 250 | n/a | 0.15 | 676 (124) |
| Elixir | 1.20.5 on Erlang/OTP 29.2.1 | `MIX_ENV=prod mix release` | 66.734 | 16.586 | 715 / 437 | n/a | 0.85 | 735 (114) |
| Gleam | 1.19.2 on Erlang/OTP 29.2.1 | `gleam export erlang-shipment` | 86.940 | 19.953 | 683 / 539 | n/a | 0.48 | 1249 (199) |
| Python | CPython 3.15.3 | none: `python3 -m backtest` | 185.942 | 186.568 | 113 / 209 | n/a | n/a | 482 (96) |

Compute seconds, medians of 3 runs, step 16. Lines include comments and blank lines; OCaml counts its 12-line C clock stub and MoonBit its 55-line C thread file.

- **MoonBit's threads are not MoonBit's.** Its core library has no threads, so the agent wrote `app/threads.c` (pthread create and join) and gives each worker its own copy of the candles, made inside the compute time; hence 163 MB at 8 threads.
- **"Threads" on the Erlang VM** are processes run by the VM's schedulers (Elixir: `Task.async_stream`; Gleam: one process per slice of units). Both share the candles read-only through `persistent_term`.
- **Python** uses `threading` as the specification asks; with the GIL, 8 threads are as slow as 1.
- **Agents:** same prompt template, effort medium, but model claude-opus-5-5. Effort, errors and tries are in [REPORT.md](REPORT.md#six-languages-added-30-december-2026); session detail in [RESULTS-DETAILS.md](RESULTS-DETAILS.md#six-languages-added-30-december-2026).

## Python, faster variants (not ranked)

[python-fast/](python-fast/) keeps the same four modules and runs them six ways on CPython 3.15.2: interpreted, compiled
with mypyc or Cython, each with the GIL or free-threaded. `run_mp.py` changes the source (forked processes instead of
threads), so none of this replaces the ranked CPython figure. Apple M1, step 16, median of 3 rounds, seconds; all 57
runs wrote the expected output, and the C control took 3.58 to 3.61 s.

| Variant | 1 thread | 8 threads | 8 processes |
|---|---|---|---|
| interpreted, GIL | 189.9 | 191.1 | 40.6 |
| interpreted, free-threaded | 223.1 | 57.8 | 46.7 |
| mypyc, GIL | 237.0 | 236.7 | 50.1 |
| mypyc, free-threaded | 263.0 | 70.0 | 55.0 |
| Cython, GIL | 185.7 | 186.4 | 39.3 |
| Cython, free-threaded | 215.7 | 63.7 | 46.6 |

- The gain comes from using the 8 cores, not from compiling: Cython saves 2%, mypyc costs 25% on these unchanged sources (cause: the hot functions have no type annotations; an annotated copy of the indicator module alone ran in 11.2 s against 18.8 s interpreted on a step-96 run on the M5, same output; the sources were not changed).
- Free-threading makes threads work (57.8 s) but costs 17% on one thread; processes on the GIL build are still faster.
- The load on the machine reached 52 during one run (195 s for a 47 s variant); the median leaves it out.
