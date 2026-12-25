# langbench (Blood), second version

The backtest of [`../SPEC.md`](../SPEC.md) in Blood 0.0.22, standard library only: [`../blood`](../blood) reworked after reading
[The Book of Blood](https://thebookofblood.org/) and `blood guide perf`. Same two build commands, same results files, same work per unit.

**Result (Apple M1, step 16):** light build 4.400 s to 1.188 s on 1 thread (3.7x) and 0.843 s to 0.255 s on 8 threads (3.3x); build without
optimisation 27.56 s to 15.56 s (1.8x). Without the explicit vectors (`std.simd`) the light build gets to 3.148 s (1.4x).

## Build, test, run

From this folder, with `blood` = `~/.blood/bin/blood` (needs Clang 16+):

```sh
blood check && blood lint && blood test                          # types, lints, unit tests
blood build langbench.main --dev -o bin/langbench-none           # no optimisation
blood build langbench.light.main --opt 1 -o bin/langbench-light  # light optimisation

bin/langbench-light ../data ../out/blood-v2-light.txt 10 16      # <data_dir> <out_file> <threads> [step]
./verify.sh                                                      # all of the above, compared with ../expected
./verify.sh full                                                 # also step 1 (light build, 10 threads)
```

Create `bin/` first (`mkdir -p bin`). Exit codes, layout and the notes on threads are those of [`../blood/README.md`](../blood/README.md).
Only `src/indicators.blood`, `src/simulation.blood` and `src/indicators_tests.blood` differ in code.

## Changes kept

M1 seconds are development medians, step 16, light build, 1 thread; "this Mac" is an M5 in use, so noisy.

| Step | Change | Source | Measured |
|---|---|---|---|
| A | Channel: highs and lows scanned in one loop, not two | Appendix A (measure, then one change), `blood profile --lines`: 46% of the time was the two scans | this Mac 4.91 to 4.02 s |
| B | The two EMAs, the ATR and the RSI in one pass, so their dependency chains overlap | Appendix A ("is its algorithm suited to the workload?") | this Mac 4.02 to 3.44 s; M1 3.39 s |
| C | Slope and channel: four bars at once, one window per lane of `simd<f64, 4>` | Chapter 3 names `simd<..>`; the API is in `blood guide perf` (SIMD, `load_slice`), to which Appendix A points | this Mac 3.44 to 2.30 s |
| D | Channel: eight bars at once | same | this Mac about 5% fewer cycles than C; M1 1.56 s |
| E2 | Running RSI averages as plain `f64` locals instead of a 32-byte struct, which went through memory on every bar | Appendix A (`--fn .. --asm`), own reading of the machine code | M1 1.56 to 1.41 s (with E, see below) |
| G, H, I | True range and RSI value back inside the pass; slope eight bars at once; the extra column removed | same as C | M1 1.41 to 1.24 s |
| K | Simulation: columns cut to one length once before the loop | `blood profile` finding ("slice src[start..end] once before loop"), Chapter 5 (views) | M1 1.24 to 1.20 s |
| L | Signal: the rarest condition (breakout) tested first; same result | Appendix A | M1 1.20 to 1.19 s |

Reverted, because they did not help: **E**, true range and RSI value as separate vector passes (more cycles than D; even with the
chains repaired, 1.41 s against 1.33 s inline); **J**, channel sixteen bars at once (1.255 s against 1.236 s).

## What to know before comparing with the other languages

- **Explicit vectors.** C, D and H use `std.simd`. Each bar still scans its own whole window, `O(len)` and `O(b)` per bar, with the scalar
  operations in the scalar order, and nothing is shared between bars or units. But the other languages of the bench are written with
  scalar loops: for a like-for-like comparison use the scalar row below. A and B are open to every language too.
- **No fused multiply-add:** `std.simd.f64x4.fma` is not used, and the light binary contains no `fmla`.
- **Safety:** `load_slice` and `store_slice` are bounds-checked; overflow and bounds checks are on in both builds. No attribute other than
  `@derive`, no unsafe block, no `BLOOD_*` variable.

## Timings

Apple M1 (8 cores, 8 GB), step 16, compute seconds printed by the program, runs alternated old / new / scalar after a warm-up. All
results files byte-identical to `../expected`. "Scalar" is this version without `std.simd` (a development variant, not delivered; its source
is in `../out/blood-redo/src-S`).

| Step 16 | Runs each | Old: median (min to max) | New: median (min to max) | Old / new | Scalar, for comparison |
|---|---|---|---|---|---|
| light, 1 thread | 7 | 4.400 s (4.361 to 4.451) | 1.188 s (1.186 to 1.191) | 3.7x | 3.148 s (3.120 to 3.155) |
| light, 8 threads | 7 | 0.843 s (0.841 to 0.895) | 0.255 s (0.253 to 0.257) | 3.3x | 0.613 s (0.609 to 0.620) |
| none, 1 thread | 5 | 27.564 s (27.537 to 27.609) | 15.564 s (15.522 to 15.713) | 1.8x | not timed |

| | Old | New |
|---|---|---|
| Peak memory, light, 1 / 8 threads | 32.9 / 62.0 MB | 32.9 / 62.7 MB |
| Peak memory, none, 1 thread | 33.3 MB | 33.4 MB |
| Binary, light / none | 469,580 / 1,348,859 bytes | 469,596 / 1,366,379 bytes |
| Build time, light / none, median of 3 | 1.44 / 1.29 s | 1.54 / 1.49 s |
| Source lines, without / with tests | 871 / 1,123 | 976 / 1,277 |

**Machine state.** Not fully idle. `bin/backtestd-lbsave` was loaded but asleep: 0.0% CPU, 2.10 s of CPU in total before and 2.13 s after.
Of the macOS services, `signpost_reporter` was at 11% before (one core a few minutes earlier) and `mediaanalysisd` used one core at the
check after the light runs; neither was running at the end. This can only slow the 8-thread runs; their spread was 2% (new) and 6% (old).
No thermal warning. Load average 2.0 before, 2.4 between, 2.0 after.
Build times come from the M5 while it was in use (load above 30) with Blood's global cache kept: read them as "no visible difference".

## Not applied: needs a flag, an attribute or a variable

From the book and `blood guide perf`; none was tried, so no gain is claimed.

- `--release`, `--opt 3`: a higher optimisation level than the bench allows; effect not known.
- `--lto thin`: inlining across modules. `--pgo generate` then `--pgo use=`: layout and inlining from a profile.
- `@inline` / `@inline(always)` on `true_range` and `rsi_value`, called once per bar in the light build.
- `@overflow(wrap)`: no overflow checks on index arithmetic; changes what the program means on overflow.
- `BLOOD_CPU`: another target processor. `BLOOD_THREADS`: pool width. `BLOOD_RT_NOCACHE`: debugging only.

`std.simd.f64x4.fma` would be a source change, but SPEC 2.3 forbids it.

## Skipped or not checked

- Step 1 was not timed on the M1, and 8 threads not timed there for the build without optimisation.
- The scalar variant was checked at step 16 only, and its build without optimisation was run once, on the M5.
- The book was read through a page-to-text tool that summarises: the home page, introduction, 16 chapters and 3 appendices were opened, but not word for word.
- Loading, formatting and threads were left as they were: together under 0.1 s of a light run.

## Attempt log

Every build, check, test, profile and verification run, in order. A timing row is one series of alternated runs; every run of a series was
compared with `../expected`. The errors are compiler errors, failed tests, results files that differ.

| # | Command | ok | Compiler errors | Test failures | Mismatches | Note |
|---|---|---|---|---|---|---|
| 1 | `blood check` | yes | 0 | 0 | 0 | baseline check |
| 2 | `blood build langbench.light.main --opt 1 -o bin/langbench-light` | yes | 0 | 0 | 0 | baseline light build |
| 3 | `bin/langbench-light ../data ../out/blood-redo/o.txt 1 16` | yes | 0 | 0 | 0 | baseline step16 1T |
| 4 | `blood profile --bin bin/langbench-light --lines --runs 2 -- ../data ../out/blood-redo/o.txt 1 16` | no | 0 | 0 | 0 | profile of the light binary by line (exit 3: stdout holds timings, so the profiler checksum differs between runs; names stripped) |
| 5 | `blood profile langbench.light.main --lines --no-checksum --runs 2 -- ../data ../out/blood-redo/o.txt 1 16` | no | 0 | 0 | 0 | profile langbench.light.main (own profile build) by line (blood was not on PATH in my script) |
| 6 | `blood profile langbench.light.main --static` | no | 0 | 0 | 0 | static traps and spills left (blood was not on PATH in my script) |
| 7 | `blood profile langbench.light.main --lines --no-checksum --runs 2 -- ../data ../out/blood-redo/o.txt 1 16` | yes | 0 | 0 | 0 | profile langbench.light.main (own profile build) by line |
| 8 | `blood profile langbench.light.main --static` | yes | 0 | 0 | 0 | static traps and spills left |
| 9 | `blood build langbench.light.main --opt 1 -o bin/langbench-light` | yes | 0 | 0 | 0 | A: channel, highs and lows in one loop (light build) |
| 10 | `5 alternated step-16 1T runs old/new` | yes | 0 | 0 | 0 | A: channel, highs and lows in one loop: old 4.903 4.904 4.907 4.918 4.937  / new 4.014 4.018 4.022 4.027 4.029  |
| 11 | `blood build langbench.light.main --opt 1 -o bin/langbench-light` | yes | 0 | 0 | 0 | B: EMAs, ATR and RSI in one pass (light build) |
| 12 | `5 alternated step-16 1T runs old/new` | yes | 0 | 0 | 0 | B: EMAs, ATR and RSI in one pass: old 4.899 4.903 4.937 4.939 5.119  / new 3.410 3.441 3.443 3.450 3.571  |
| 13 | `blood build langbench.light.main --opt 1 -o bin/langbench-light` | yes | 0 | 0 | 0 | C: slope and channel four bars at a time with std.simd (light build) |
| 14 | `5 alternated step-16 1T runs old/new` | yes | 0 | 0 | 0 | C: slope and channel four bars at a time with std.simd: old 4.972 5.023 5.519 6.654 10.155  / new 2.242 2.246 2.295 2.781 4.277  |
| 15 | `blood profile langbench.light.main --lines --limit 14 --no-checksum --runs 2 -- ../data ../out/blood-redo/o.txt 1 16` | yes | 0 | 0 | 0 | profile after C |
| 16 | `blood build langbench.light.main --opt 1 -o bin/langbench-light` | no | 2 | 0 | 0 | D: channel eight bars at a time (light build) (my edit script emptied indicators.blood) |
| 17 | `5 alternated step-16 1T runs old/new` | no | 0 | 0 | 0 | D: channel eight bars at a time: old 5.412 5.671 6.515 8.008 22.616  / new 2.239 2.836 3.132 3.345 3.804  (INVALID: build 16 failed, this timed the binary of C) |
| 18 | `blood build langbench.light.main --opt 1 -o bin/langbench-light` | yes | 0 | 0 | 0 | D: channel eight bars at a time (fixed) (light build) |
| 19 | `5 alternated step-16 1T runs old/new` | yes | 0 | 0 | 0 | D: channel eight bars at a time (fixed): old 6.155 6.297 8.566 8.688 15.084  / new 2.835 2.849 3.111 4.531 5.848  |
| 20 | `blood build langbench.light.main --opt 1 -o bin/langbench-light` | yes | 0 | 0 | 0 | rebuild C as a reference |
| 21 | `blood build langbench.light.main --opt 1 -o bin/langbench-light` | yes | 0 | 0 | 0 | D against C (light build) |
| 22 | `5 alternated step-16 1T runs, ref=light-C` | yes | 0 | 0 | 0 | D against C: seconds: ref 2.262 2.880 3.218 3.648 7.811 / new 2.110 2.423 3.165 3.286 3.351 / Gcycles: ref 5.13 5.50 5.83 5.94 5.95 / new 4.93 4.97 5.25 5.40 5.48  |
| 23 | `blood build langbench.light.main --opt 1 -o bin/langbench-light` | yes | 0 | 0 | 0 | E: true range and RSI value as vector passes, against D (light build) |
| 24 | `5 alternated step-16 1T runs, ref=light-D` | yes | 0 | 0 | 0 | E: true range and RSI value as vector passes, against D: seconds: ref 2.416 2.595 2.633 3.720 4.847 / new 2.478 2.615 3.750 4.203 4.358 / Gcycles: ref 5.04 5.13 5.14 5.31 5.35 / new 5.31 5.34 5.36 5.58 5.63  |
| 25 | `blood profile langbench.light.main --lines --limit 14 --no-checksum --runs 2 -- ../data ../out/blood-redo/o.txt 1 16` | no | 1 | 0 | 0 | profile of E (the tests still called the removed rsi) |
| 26 | `blood build langbench.light.main --opt 1 -o bin/langbench-light` | yes | 0 | 0 | 0 | E2: running RSI averages kept as plain f64 locals, against D (light build) |
| 27 | `5 alternated step-16 1T runs, ref=light-D` | yes | 0 | 0 | 0 | E2: running RSI averages kept as plain f64 locals, against D: seconds: ref 2.105 2.287 2.438 2.784 3.145 / new 2.003 2.080 2.122 2.283 3.049 / Gcycles: ref 4.74 4.84 5.14 5.19 5.38 / new 4.38 4.46 4.47 4.54 5.03  |
| 28 | `blood test` | yes | 0 | 0 | 0 | tests for the new indicator functions |
| 29 | `blood profile langbench.light.main --lines --limit 14 --no-checksum --runs 2 -- ../data ../out/blood-redo/o.txt 1 16` | yes | 0 | 0 | 0 | profile of E2 |
| 30 | `blood build langbench.light.main --opt 1 -o bin/langbench-light` | no | 1 | 0 | 0 | variant G true range and RSI value back inside the pass:  (light build) (my copy script left an empty src/: no source found) |
| 31 | `blood build langbench.light.main --opt 1 -o bin/langbench-light` | no | 1 | 0 | 0 | variant H slope eight bars at a time:  (light build) (my copy script left an empty src/: no source found) |
| 32 | `blood build langbench.light.main --opt 1 -o bin/langbench-light` | no | 1 | 0 | 0 | variant S scalar only, no std.simd:  (light build) (my copy script left an empty src/: no source found) |
| 33 | `3 alternated step-16 1T runs on the M1: old S B D E2 G H` | no | 0 | 0 | 0 | B: 3.328 3.346 3.390 / D: 1.542 1.573 1.562 / old: 4.374 4.371 4.395 / G: -DIFF -DIFF -DIFF / H: -DIFF -DIFF -DIFF / S: -DIFF -DIFF -DIFF / E2: 1.383 1.401 1.409 /  (G, H and S were not built: 9 runs did not start) |
| 34 | `blood build langbench.light.main --opt 1 -o bin/langbench-light` | yes | 0 | 0 | 0 | variant G: true range and RSI value back inside the pass (light build) |
| 35 | `blood build langbench.light.main --opt 1 -o bin/langbench-light` | yes | 0 | 0 | 0 | variant H: slope eight bars at a time (light build) |
| 36 | `blood build langbench.light.main --opt 1 -o bin/langbench-light` | yes | 0 | 0 | 0 | variant S: scalar only, no std.simd (light build) |
| 37 | `3 alternated step-16 1T runs on the M1: old S B E2 G H` | yes | 0 | 0 | 0 | B: 3.326 3.388 3.388 / old: 4.384 4.372 4.373 / G: 1.325 1.323 1.327 / H: 1.299 1.301 1.302 / S: 3.109 3.154 3.145 / E2: 1.409 1.411 1.409 /  |
| 38 | `blood build langbench.light.main --opt 1 -o bin/langbench-light` | yes | 0 | 0 | 0 | variant I: G and H together, extra passes and column removed (light build) |
| 39 | `blood test` | yes | 0 | 0 | 0 | tests for I |
| 40 | `blood check` | yes | 0 | 0 | 0 | check I |
| 41 | `blood lint` | yes | 0 | 0 | 0 | lint I |
| 42 | `blood build langbench.light.main --opt 1 -o bin/langbench-light` | yes | 0 | 0 | 0 | variant J: channel sixteen bars at a time (light build) |
| 43 | `blood build langbench.light.main --opt 1 -o bin/langbench-light` | yes | 0 | 0 | 0 | variant K: simulation columns sliced once to the same length (light build) |
| 44 | `5 alternated step-16 1T runs on the M1: I J K` | yes | 0 | 0 | 0 | I: 1.215 1.234 1.236 1.236 1.236 / J: 1.241 1.255 1.255 1.255 1.253 / K: 1.208 1.203 1.204 1.202 1.203 /  |
| 45 | `blood profile langbench.light.main --lines --limit 14 --no-checksum --runs 2 -- ../data ../out/blood-redo/o.txt 1 16` | yes | 0 | 0 | 0 | profile of K |
| 46 | `blood build langbench.light.main --opt 1 -o bin/langbench-light` | yes | 0 | 0 | 0 | variant L: breakout condition tested first (light build) |
| 47 | `5 alternated step-16 1T runs on the M1: K L` | yes | 0 | 0 | 0 | K: 1.189 1.202 1.200 1.204 1.203 / L: 1.171 1.187 1.187 1.190 1.187 /  |
| 48 | `blood build langbench.main --dev -o bin/langbench-none` | yes | 0 | 0 | 0 | dev build of K |
| 49 | `blood build langbench.main --dev -o bin/langbench-none` | yes | 0 | 0 | 0 | dev build of S |
| 50 | `../out/blood-redo/none-old ../data ../out/blood-redo/n.txt 1 16` | yes | 0 | 0 | 0 | dev build of old, step 16, 1 thread |
| 51 | `../out/blood-redo/none-K ../data ../out/blood-redo/n.txt 1 16` | yes | 0 | 0 | 0 | dev build of K, step 16, 1 thread |
| 52 | `../out/blood-redo/none-S ../data ../out/blood-redo/n.txt 1 16` | yes | 0 | 0 | 0 | dev build of S, step 16, 1 thread |
| 53 | `blood check` | yes | 0 | 0 | 0 | final: check |
| 54 | `blood lint` | yes | 0 | 0 | 0 | final: lint |
| 55 | `blood test` | yes | 0 | 0 | 0 | final: tests |
| 56 | `blood build langbench.main --dev -o bin/langbench-none` | yes | 0 | 0 | 0 | final: dev build |
| 57 | `blood build langbench.light.main --opt 1 -o bin/langbench-light` | yes | 0 | 0 | 0 | final: light build |
| 58 | `bash -c bin/langbench-light ../data ../out/blood-v2-light-t1-step16.txt 1 16 && cmp ../out/blood-v2-light-t1-step16.txt ../expected/step16.txt && echo identical` | yes | 0 | 0 | 0 | final: light, 1 threads, step 16, cmp with expected |
| 59 | `bash -c bin/langbench-light ../data ../out/blood-v2-light-t8-step16.txt 8 16 && cmp ../out/blood-v2-light-t8-step16.txt ../expected/step16.txt && echo identical` | yes | 0 | 0 | 0 | final: light, 8 threads, step 16, cmp with expected |
| 60 | `bash -c bin/langbench-light ../data ../out/blood-v2-light-t10-step1.txt 10 1 && cmp ../out/blood-v2-light-t10-step1.txt ../expected/step1.txt && echo identical` | yes | 0 | 0 | 0 | final: light, 10 threads, step 1, cmp with expected |
| 61 | `bash -c bin/langbench-none ../data ../out/blood-v2-none-t1-step16.txt 1 16 && cmp ../out/blood-v2-none-t1-step16.txt ../expected/step16.txt && echo identical` | yes | 0 | 0 | 0 | final: none, 1 threads, step 16, cmp with expected |
| 62 | `bash -c bin/langbench-none ../data ../out/blood-v2-none-t8-step16.txt 8 16 && cmp ../out/blood-v2-none-t8-step16.txt ../expected/step16.txt && echo identical` | yes | 0 | 0 | 0 | final: none, 8 threads, step 16, cmp with expected |
| 63 | `bash -c bin/langbench-none ../data ../out/blood-v2-none-t10-step1.txt 10 1 && cmp ../out/blood-v2-none-t10-step1.txt ../expected/step1.txt && echo identical` | yes | 0 | 0 | 0 | final: none, 10 threads, step 1, cmp with expected |
| 64 | `timed clean build 1 of old none` | yes | 0 | 0 | 0 | 2.03 s |
| 65 | `timed clean build 1 of old light` | yes | 0 | 0 | 0 | 1.45 s |
| 66 | `timed clean build 1 of new none` | yes | 0 | 0 | 0 | 1.49 s |
| 67 | `timed clean build 1 of new light` | yes | 0 | 0 | 0 | 1.54 s |
| 68 | `timed clean build 2 of old none` | yes | 0 | 0 | 0 | 1.11 s |
| 69 | `timed clean build 2 of old light` | yes | 0 | 0 | 0 | 1.24 s |
| 70 | `timed clean build 2 of new none` | yes | 0 | 0 | 0 | 1.08 s |
| 71 | `timed clean build 2 of new light` | yes | 0 | 0 | 0 | 1.17 s |
| 72 | `timed clean build 3 of old none` | yes | 0 | 0 | 0 | 1.29 s |
| 73 | `timed clean build 3 of old light` | yes | 0 | 0 | 0 | 1.44 s |
| 74 | `timed clean build 3 of new none` | yes | 0 | 0 | 0 | 2.30 s |
| 75 | `timed clean build 3 of new light` | yes | 0 | 0 | 0 | 1.85 s |
| 76 | `final M1 run warm: old-light, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 4.378 s, identical=yes |
| 77 | `final M1 run warm: old-light, 8 thread(s), step 16` | yes | 0 | 0 | 0 | 0.863 s, identical=yes |
| 78 | `final M1 run warm: new-light, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 1.170 s, identical=yes |
| 79 | `final M1 run warm: new-light, 8 thread(s), step 16` | yes | 0 | 0 | 0 | 0.260 s, identical=yes |
| 80 | `final M1 run warm: scalar-light, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 3.104 s, identical=yes |
| 81 | `final M1 run warm: scalar-light, 8 thread(s), step 16` | yes | 0 | 0 | 0 | 0.629 s, identical=yes |
| 82 | `final M1 run warm: old-none, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 27.186 s, identical=yes |
| 83 | `final M1 run warm: new-none, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 15.558 s, identical=yes |
| 84 | `final M1 run 1: old-light, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 4.361 s, identical=yes |
| 85 | `final M1 run 1: new-light, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 1.188 s, identical=yes |
| 86 | `final M1 run 1: scalar-light, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 3.120 s, identical=yes |
| 87 | `final M1 run 1: old-light, 8 thread(s), step 16` | yes | 0 | 0 | 0 | 0.841 s, identical=yes |
| 88 | `final M1 run 1: new-light, 8 thread(s), step 16` | yes | 0 | 0 | 0 | 0.253 s, identical=yes |
| 89 | `final M1 run 1: scalar-light, 8 thread(s), step 16` | yes | 0 | 0 | 0 | 0.617 s, identical=yes |
| 90 | `final M1 run 2: old-light, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 4.376 s, identical=yes |
| 91 | `final M1 run 2: new-light, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 1.188 s, identical=yes |
| 92 | `final M1 run 2: scalar-light, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 3.148 s, identical=yes |
| 93 | `final M1 run 2: old-light, 8 thread(s), step 16` | yes | 0 | 0 | 0 | 0.841 s, identical=yes |
| 94 | `final M1 run 2: new-light, 8 thread(s), step 16` | yes | 0 | 0 | 0 | 0.255 s, identical=yes |
| 95 | `final M1 run 2: scalar-light, 8 thread(s), step 16` | yes | 0 | 0 | 0 | 0.609 s, identical=yes |
| 96 | `final M1 run 3: old-light, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 4.424 s, identical=yes |
| 97 | `final M1 run 3: new-light, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 1.188 s, identical=yes |
| 98 | `final M1 run 3: scalar-light, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 3.145 s, identical=yes |
| 99 | `final M1 run 3: old-light, 8 thread(s), step 16` | yes | 0 | 0 | 0 | 0.842 s, identical=yes |
| 100 | `final M1 run 3: new-light, 8 thread(s), step 16` | yes | 0 | 0 | 0 | 0.256 s, identical=yes |
| 101 | `final M1 run 3: scalar-light, 8 thread(s), step 16` | yes | 0 | 0 | 0 | 0.613 s, identical=yes |
| 102 | `final M1 run 4: old-light, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 4.372 s, identical=yes |
| 103 | `final M1 run 4: new-light, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 1.187 s, identical=yes |
| 104 | `final M1 run 4: scalar-light, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 3.134 s, identical=yes |
| 105 | `final M1 run 4: old-light, 8 thread(s), step 16` | yes | 0 | 0 | 0 | 0.878 s, identical=yes |
| 106 | `final M1 run 4: new-light, 8 thread(s), step 16` | yes | 0 | 0 | 0 | 0.255 s, identical=yes |
| 107 | `final M1 run 4: scalar-light, 8 thread(s), step 16` | yes | 0 | 0 | 0 | 0.620 s, identical=yes |
| 108 | `final M1 run 5: old-light, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 4.410 s, identical=yes |
| 109 | `final M1 run 5: new-light, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 1.187 s, identical=yes |
| 110 | `final M1 run 5: scalar-light, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 3.149 s, identical=yes |
| 111 | `final M1 run 5: old-light, 8 thread(s), step 16` | yes | 0 | 0 | 0 | 0.843 s, identical=yes |
| 112 | `final M1 run 5: new-light, 8 thread(s), step 16` | yes | 0 | 0 | 0 | 0.257 s, identical=yes |
| 113 | `final M1 run 5: scalar-light, 8 thread(s), step 16` | yes | 0 | 0 | 0 | 0.612 s, identical=yes |
| 114 | `final M1 run 6: old-light, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 4.451 s, identical=yes |
| 115 | `final M1 run 6: new-light, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 1.186 s, identical=yes |
| 116 | `final M1 run 6: scalar-light, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 3.155 s, identical=yes |
| 117 | `final M1 run 6: old-light, 8 thread(s), step 16` | yes | 0 | 0 | 0 | 0.895 s, identical=yes |
| 118 | `final M1 run 6: new-light, 8 thread(s), step 16` | yes | 0 | 0 | 0 | 0.254 s, identical=yes |
| 119 | `final M1 run 6: scalar-light, 8 thread(s), step 16` | yes | 0 | 0 | 0 | 0.613 s, identical=yes |
| 120 | `final M1 run 7: old-light, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 4.400 s, identical=yes |
| 121 | `final M1 run 7: new-light, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 1.191 s, identical=yes |
| 122 | `final M1 run 7: scalar-light, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 3.151 s, identical=yes |
| 123 | `final M1 run 7: old-light, 8 thread(s), step 16` | yes | 0 | 0 | 0 | 0.880 s, identical=yes |
| 124 | `final M1 run 7: new-light, 8 thread(s), step 16` | yes | 0 | 0 | 0 | 0.256 s, identical=yes |
| 125 | `final M1 run 7: scalar-light, 8 thread(s), step 16` | yes | 0 | 0 | 0 | 0.612 s, identical=yes |
| 126 | `final M1 run 1: old-none, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 27.564 s, identical=yes |
| 127 | `final M1 run 1: new-none, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 15.713 s, identical=yes |
| 128 | `final M1 run 2: old-none, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 27.551 s, identical=yes |
| 129 | `final M1 run 2: new-none, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 15.522 s, identical=yes |
| 130 | `final M1 run 3: old-none, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 27.609 s, identical=yes |
| 131 | `final M1 run 3: new-none, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 15.564 s, identical=yes |
| 132 | `final M1 run 4: old-none, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 27.602 s, identical=yes |
| 133 | `final M1 run 4: new-none, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 15.529 s, identical=yes |
| 134 | `final M1 run 5: old-none, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 27.537 s, identical=yes |
| 135 | `final M1 run 5: new-none, 1 thread(s), step 16` | yes | 0 | 0 | 0 | 15.585 s, identical=yes |
| 136 | `./verify.sh` | yes | 0 | 0 | 0 | verify.sh as delivered (check, lint, test, both builds, step 16 at 10 and 1 threads) |
