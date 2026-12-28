# Results

**Task:** one backtest (`SPEC.md`), 1,008 units (`step` 16), timed on an Apple M1. **Lower is faster.** Every output is identical to `expected/`.

## Ranking

Light build, compute time in seconds. "–" means not ranked: an extra optimised build, shown for interest.

| Rank | Language | 1 thread | vs fastest | 8 threads |
|---|---|---|---|---|
| – | Swift `-Ounchecked` ¹ | 3.373 | 0.94x | 0.648 |
| – | Rust `release-local` ² | 3.476 | 0.97x | 0.669 |
| – | Kujo, one bundled file ³ | 922.09 | 257x | 380.90 |
| **1** | **Swift** | **3.585** | **1.00x** | **0.69** |
| 2 | Objective-C | 3.645 | 1.02x | 0.68 |
| 2 | Zig | 3.645 | 1.02x | 0.69 |
| 4 | C | 3.790 | 1.06x | 0.72 |
| 5 | Rust | 4.012 | 1.12x | 0.77 |
| 6 | Blood | 4.463 | 1.24x | 0.86 |
| 7 | Lisp | 4.539 | 1.27x | 0.86 |
| 8 | V | 4.691 | 1.31x | 0.88 |
| 9 | Nim | 6.233 | 1.74x | 1.18 |
| 10 | Go | 7.927 | 2.21x | 1.36 |
| 11 | Sweat | 24.71 | 6.89x | 4.67 |
| 12 | Kujo | 3399.06 | 948x | 899.39 |

¹ Safety checks removed (overflow included). 4% faster than plain `release` (3.515 s) in its session.
² opt-level 3 plus incremental. 12% faster than `light` (3.933 s) in its session.
³ The same Kujo code merged into one file (imported functions run far slower). Still slowest; one run each, 28 December 2026.

### How to read it

- **The top group is close.** Swift to C are within 6%; treat them as one group (see [Is the comparison fair](#is-the-comparison-fair)).
- **"Light" differs by language.** Swift, Zig, Go and V (`-prod`) are fully optimised; C, Objective-C, Rust, Nim and Blood are at level 1.
- **Sessions differ.** Ranks come from separate runs, each with controls (24 to 28 December 2026). All figures are in `results.json`.
- **Versions:** V is master `e4c91e9` with plain `-prod`; Blood is the first version; Sweat is 1.2.4; Kujo is its bytecode VM (26 December, one run each).
  The other languages are from the first run (24 December, 102 runs).
- **Without optimisation** the order changes completely: Lisp 6.5 s, then Objective-C, C, Go, V and Zig at 17 to 20 s, Blood 28 s, Rust 39 s, Nim 44 s,
  Swift 539 s (150 times its light build). See [Build without optimisation](#build-without-optimisation-none).

## Extra builds and second attempts (not ranked)

The other languages did not get these tries.

| Program | 1 thread | 8 threads | What it is |
|---|---|---|---|
| Blood redo, `blood-v2/` | 1.188 | 0.255 | second attempt with explicit vectors (`std.simd`) |
| Blood redo without `std.simd` | 3.148 | 0.613 | like-for-like figure; development variant, not delivered |
| Rust `release-local` | 3.476 | 0.669 | opt-level 3 plus incremental |
| Swift `-Ounchecked` | 3.373 | 0.648 | safety checks removed |
| Sweat, patched compiler | 7.36 | 1.46 | `sweat-lang` `4a638fa`, **not an official release** (1.2.4: 24.72 s, C: 3.79 s, same session) |

**Blood redo.** The verifier's verdict is "holds with caveats": 1.19 s with `std.simd`, 3.196 s without (about 3.2 s), 4.386 s for the first version.
Without optimisation: 15.56 s, against 27.56 s for the first version.

## Compiler settings tried (28 December 2026)

### Rust

| Build | 1 thread | 8 threads |
|---|---|---|
| `light` (opt-level 1) | 3.933 | 0.757 |
| `release` (opt-level 3) | 3.475 | 0.669 |
| `release-local` (release + incremental) | 3.476 | 0.669 |
| C control | 3.716 | 0.710 |

- The speed comes from opt-level 3; incremental changes nothing at run time here.
- Incremental helps rebuilds after one added line: 0.86 s to 0.31 s (clean: 1.19 s and 0.88 s; `light`: 0.66 s rebuild, 0.81 s clean).
  The build Mac was heavily loaded (about 200), so these build times are indicative only.
- The `sha2` setting does not apply: no dependencies.

### Swift

| Setting added to `release` | 1 thread | 8 threads | Effect |
|---|---|---|---|
| none | 3.515 | 0.678 | whole-module optimisation is already on |
| `-Xswiftc -Ounchecked` | 3.373 | 0.648 | 4% faster, safety checks gone |
| `-Xswiftc -enforce-exclusivity=unchecked` | 3.515 | 0.678 | none |
| `-Xswiftc -cross-module-optimization` | 3.520 | 0.678 | none |
| `--experimental-lto-mode=full` | 3.581 | 0.692 | 2% slower |

### Go, Sweat and Kujo: was a setting missed?

| Entry | Tried | 1 thread | 8 threads | Result |
|---|---|---|---|---|
| Go | current `light` | 7.778 | 1.334 | |
| Go | no bounds checks (`-gcflags=all=-B`) | 7.745 | 1.321 | no real gain |
| Go | Go 1.26.11 | 7.792 | 1.335 | no gain |
| Go | 1.26.11 with PGO; with PGO and `-B` | 7.780; 7.756 | 1.332; 1.323 | no real gain |
| Sweat | current `--release` (1.2.4) | 24.709 | 4.617 | |
| Sweat | `--fast-math` (changes float rules) | 24.376 | 4.616 | no real gain |
| Kujo | two files, as delivered | 3399.06 | 899.39 | |
| Kujo | one bundled file | 922.09 | 380.90 | **3.7x and 2.4x faster**, output identical |

Go medians of 3; Sweat 8-thread medians of 3, 1 thread one run; Kujo one run each (the older 8-thread run was under heavy load, so 2.4x may be overstated).
Sweat's `--pgo` does not work on macOS. For Kujo, `--auto-jit` gave nothing on the two-file version and `--jit` crashes. To rebuild the bundle:

```bash
{ sed 's/^export //' kujo/bt.kujo; sed '/^from bt import/d' kujo/main.kujo; } > bundle.kujo
kujo run --scheduler-no-timeout bundle.kujo -- data out.txt 8 16
```

## V has had three figures

| 1 thread | What it was |
|---|---|
| 3.67 s | first run, custom parameters (array bounds checks removed) |
| 17.40 s | redo, plain `-prod`, V 0.5.3: a build problem (cached builtin modules built without `-flto`, so `array.get` and others are not inlined) |
| 4.69 s | V master, where it is fixed: **the ranked figure** |

Same session: 0.5.3 `-prod` 17.35 s; with `-nocache` added (not ranked) 4.74 s; default build 72.30 s (0.5.3) and 61.59 s (master); C control 3.80 s.

## Light build, all measurements

| Language | Build s | Load s | 1T compute s | 1T wall s | 1T runs | 8T compute s | 8T wall s | 8T speed-up | Peak MB 1T / 8T | Binary KB | Output identical |
|---|---|---|---|---|---|---|---|---|---|---|---|
| V (first run, custom `-cc clang -O1`, not ranked; ranked `-prod`: 4.69 / 0.88) | 4.68 | 0.13 | 3.67 | 3.83 | 3 | 0.69 | 0.85 | 5.3x | 37 / 53 | 1148 | yes |
| Go | 1.47 | 0.10 | 7.93 | 8.05 | 3 | 1.36 | 1.49 | 5.8x | 28 / 49 | 2439 | yes |
| Rust | 0.53 | 0.07 | 4.01 | 4.11 | 3 | 0.77 | 0.86 | 5.2x | 29 / 58 | 585 | yes |
| C | 0.32 | 0.07 | 3.79 | 3.88 | 3 | 0.72 | 0.81 | 5.3x | 26 / 51 | 37 | yes |
| Objective-C | 0.33 | 0.07 | 3.65 | 3.75 | 3 | 0.68 | 0.79 | 5.3x | 46 / 71 | 77 | yes |
| Swift | 4.54 | 0.22 | 3.58 | 3.85 | 3 | 0.69 | 0.94 | 5.2x | 45 / 69 | 180 | yes |
| Zig | 40.63 | 0.06 | 3.65 | 3.73 | 3 | 0.69 | 0.78 | 5.3x | 26 / 51 | 583 | yes |
| Nim | 0.72 | 0.11 | 6.23 | 6.37 | 3 | 1.18 | 1.32 | 5.3x | 46 / 72 | 178 | yes |
| Lisp | 0.32 | 0.09 | 4.54 | 4.69 | 3 | 0.86 | 1.01 | 5.2x | 137 / 162 | 40966 | yes |
| Blood | 0.58 | 0.05 | 4.46 | 4.55 | 3 | 0.86 | 0.94 | 5.2x | 33 / 62 | 470 | yes |
| Kujo (bytecode VM, default) | n/a | 18.20 | 3399.06 | 3417.55 | 1 | 899.39 | 917.76 | 3.8x | 886 / 1315 | n/a | yes |

## Build without optimisation (none)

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
| Kujo | n/a | n/a | n/a | n/a | n/a | n/a | n/a | n/a | n/a | n/a | n/a |

- Kujo has one build (a bytecode VM, run with `kujo run`, no flags, no compile step), so it appears in the light table and is n/a for none. One run per thread count (1T about 57 min). The 8T run overlapped other jobs on the M1 (load average up to about 64), so its speed-up is probably understated. Peak MB = peak resident size from `/usr/bin/time -l`. Output byte-identical to `expected/step16.txt` in both runs.
- Build: median of 3 clean builds on the build Mac. Load, compute, wall: medians on the bench Mac. Wall includes process start and exit.
- 1T, 8T: 1 and 8 threads. 1T was run once when it lasted 10 s or more in `none`, otherwise 3 times; 8T always 3 times.
- Peak MB: median of the maximum resident set size from `/usr/bin/time -l` (1 MB = 1,048,576 bytes). Binary KB: 1 KB = 1,000 bytes.
- Repeated compute times differ by less than 2% from slowest to fastest, except Blood light at 8 threads (0.857 to 0.886 s, 3%).

## Source size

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

## Compilers and exact commands

| Language | Version | none | light |
|---|---|---|---|
| V (ranked) | master `e4c91e9` | `v -o bin/langbench-default .` (V's default build) | `v -prod -o bin/langbench-prod .` (V's only optimised mode) |
| V (first run, not ranked) | 0.5.3 f49c872 | `v -o bin/langbench-none .` (bundled TinyCC) | `v -cc clang -O1 -d build_label=light -o bin/langbench-light .`: a custom build, not a V mode |
| Go | 1.23.6 | `go build -gcflags='all=-N -l' -ldflags='-X main.buildLabel=none' -o bin/langbench-none ./cmd/langbench` | `go build -o bin/langbench-light ./cmd/langbench` |
| Rust | 1.101.0 | `cargo build` (opt-level 0) | `cargo build --profile light` (release with opt-level 1) |
| Rust (optimised, not ranked) | 1.101.0 | n/a | `cargo build --profile release-local` (release, opt-level 3, with `incremental = true`) |
| C | Apple clang 21.0.0 | `make none`: `-O0 -std=c17 -ffp-contract=off -pthread` | `make light`: the same with `-O1` |
| Objective-C | Apple clang 21.0.0 | `make none`: `-O0 -std=c17 -fobjc-arc -fmodules -ffp-contract=off` | `make light`: the same with `-O1` |
| Swift | Apple Swift 6.4.2 | `swift build -c debug` (`-Onone`) | `swift build -c release` (`-O`, whole module) |
| Zig | 0.17.1 | `zig build -Dcpu=apple_m1 -Doptimize=debug --prefix zig-out/none` | `zig build -Dcpu=apple_m1 -Doptimize=safe --prefix zig-out/light` |
| Nim | 2.4.4 | `nim c --nimcache:build/cache/none -o:build/none/langbench src/langbench.nim` | the same for `light` with `-d:release`; `nim.cfg` sets clang `-O1` |
| Lisp | SBCL 2.6.11 | `sbcl --dynamic-space-size 16GB --script build.lisp none` (speed 0, safety 1, debug 1) | `... build.lisp light` (speed 1, safety 1) |
| Blood | 0.0.22 | `blood build langbench.main --dev -o bin/langbench-none` | `blood build langbench.light.main --opt 1 -o bin/langbench-light` |

C and Objective-C also have warning flags (see their Makefiles). Nim passes `-ffp-contract=off` too; V does with clang. `-Dcpu=apple_m1` was added to
the Zig commands of its README: by default Zig builds for the processor of the build Mac, which is newer than the bench Mac.

## Machines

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

## Is the comparison fair

The numeric and simulation sources of all ten were read side by side. **All do the same work**: seven indicator arrays recomputed for every unit, the
direct O(length) slope and channel loops, no cached indicator, one array per price field, one set of scratch arrays per worker, units handed out
one by one. No fast-math and no hidden optimisation flag was found. The differences that remain:

1. **Optimisation level.** Swift `-O`, Zig ReleaseSafe, Go's default and V `-prod` (ranked) are full optimised builds; C, Objective-C, Rust, Nim and Blood are at level 1 (so was the first V run, with a custom `-cc clang -O1`).
   Swift's is the only light binary in which the search found vector multiplications and comparisons. At a higher level the others may gain; not measured.
2. **Safety checks.** C and Objective-C have no array bounds checks. The first V version turns them off in the indicator and simulation loops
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

## Other caveats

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
