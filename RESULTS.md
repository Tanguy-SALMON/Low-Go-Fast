# Results

One trading backtest ([SPEC.md](SPEC.md)), written in 13 languages, run on the same Apple M1.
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
| 7 | Blood | 4.46 | 0.86 | 1.26x |
| 8 | Lisp | 4.54 | 0.86 | 1.28x |
| 9 | V | 4.69 | 0.88 | 1.33x |
| 10 | Nim | 6.23 | 1.18 | 1.76x |
| 11 | Go | 7.93 | 1.36 | 2.24x |
| 12 | Sweat | 24.71 | 4.67 | 6.99x |
| 13 | Kujo | 3399 | 899 | 962x |

¹ The same Rust code built with the blog's settings (opt-level 3, incremental profile), from another session, so not ranked. Plain Rust stays at rank 6.

## What to take away

- **Places 1 to 4 are a tie.** Odin, Swift, Objective-C and Zig are within 3% of each other; Odin was measured in a later session, so its first place is not a real lead.
- **C, Rust, Blood, Lisp and V follow closely**, 7% to 33% behind.
- **Nim and Go are about 2x slower**; Sweat about 7x; Kujo, an interpreter, about 960x.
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
(see [rust/COMPILER.md](rust/COMPILER.md)). Not tried yet: Lisp `(speed 3)`, and opt-level 3 for C, Objective-C, Nim and Blood.

## Second attempts

| Program | 1 thread | Note |
|---|---|---|
| Blood, rewritten with vector instructions | 1.19 | fastest of all, but no other language used vectors |
| the same without vectors | 3.15 | the fair comparison: would rank first (other session) |
| Sweat with a patched compiler | 7.36 | not an official release |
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
| Odin | 598 | 406 | 28 | 2.21 |

¹ From V's first, custom build. Sweat was not measured here.

## Is it fair?

- **Same work everywhere.** The code of all languages was compared side by side; none caches results or uses fast-math.
- **Optimisation levels differ.** Odin, Swift, Zig, Go and V use their full optimiser; C, Objective-C, Rust, Nim, Blood and Lisp a light one.
- **Safety checks differ.** C and Objective-C do not check array bounds; the others do.
- **Separate sessions.** Results come from runs between 24 and 30 December 2026, each with a C control. Raw figures: `results.json`.

The full list of differences and caveats is in [RESULTS-DETAILS.md](RESULTS-DETAILS.md#is-the-comparison-fair).
