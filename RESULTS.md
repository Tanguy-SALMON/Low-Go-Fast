# Results

One trading backtest ([SPEC.md](SPEC.md)), written in 12 languages, run on the same Apple M1.
**Lower is faster.** Every program produced exactly the expected output.
All the detail (every measurement, commands, machines, caveats) is in [RESULTS-DETAILS.md](RESULTS-DETAILS.md).

## Ranking

Seconds to compute 1,008 strategy tests, with the normal optimised build of each language.

| Rank | Language | 1 thread | 8 threads | vs fastest |
|---|---|---|---|---|
| 1 | Swift | 3.59 | 0.69 | 1.00x |
| 2 | Objective-C | 3.65 | 0.68 | 1.02x |
| 2 | Zig | 3.65 | 0.69 | 1.02x |
| 4 | C | 3.79 | 0.72 | 1.06x |
| 5 | Rust | 4.01 | 0.77 | 1.12x |
| 6 | Blood | 4.46 | 0.86 | 1.24x |
| 7 | Lisp | 4.54 | 0.86 | 1.27x |
| 8 | V | 4.69 | 0.88 | 1.31x |
| 9 | Nim | 6.23 | 1.18 | 1.74x |
| 10 | Go | 7.93 | 1.36 | 2.21x |
| 11 | Sweat | 24.71 | 4.67 | 6.89x |
| 12 | Kujo | 3399 | 899 | 948x |

## What to take away

- **Places 1 to 4 are a tie.** Swift, Objective-C, Zig and C are within 6% of each other; small build differences could explain that gap.
- **Rust, Blood, Lisp and V follow closely**, 12% to 31% behind.
- **Nim and Go are about 2x slower**; Sweat about 7x; Kujo, an interpreter, about 950x.
- **The build setting matters as much as the language** for some: see the next section.
- **Using all 8 cores gives about 5x**, for every compiled language (the M1 has 4 fast and 4 slow cores).

## Other build settings

Tried on 28 December 2026, same source code. Not ranked: the other languages did not get the same chance.

| Language | Setting | 1 thread | Change | Worth it? |
|---|---|---|---|---|
| Rust | opt-level 3 (`release`) instead of 1 | 3.48 | **12% faster** | yes |
| Swift | `-Ounchecked` | 3.37 | 4% faster | no: removes safety checks |
| Swift | exclusivity off, cross-module, LTO | 3.52 to 3.58 | none, or slower | no |
| Go | no bounds checks, Go 1.26, PGO | 7.74 to 7.79 | under 1% | no |
| Sweat | `--fast-math` | 24.38 | about 1% | no |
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

¹ From V's first, custom build. Sweat was not measured here.

## Is it fair?

- **Same work everywhere.** The code of all languages was compared side by side; none caches results or uses fast-math.
- **Optimisation levels differ.** Swift, Zig, Go and V use their full optimiser; C, Objective-C, Rust, Nim, Blood and Lisp a light one.
- **Safety checks differ.** C and Objective-C do not check array bounds; the others do.
- **Separate sessions.** Results come from runs between 24 and 28 December 2026, each with a C control. Raw figures: `results.json`.

The full list of differences and caveats is in [RESULTS-DETAILS.md](RESULTS-DETAILS.md#is-the-comparison-fair).
