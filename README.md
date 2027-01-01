# gogogo.io

**gogogo.io** is a benchmark that answers one question: which language lets an AI agent spend the fewest tokens and get the fastest program? Lower is better.

**[Visit the page](https://tanguy-salmon.github.io/Low-Go-Fast/)**

The test explained in detail: [the second page](https://tanguy-salmon.github.io/Low-Go-Fast/test.html) (`test.html`).

One compute-heavy strategy backtest, written from scratch in twenty languages from the same specification, to compare speed,
memory, build time and code size. Every implementation must produce a results file byte-identical to `expected/`.

Results: [RESULTS.md](RESULTS.md), or open `index.html` in a browser. Rules of the calculation: [SPEC.md](SPEC.md).
The current ranking is at the top of that file; the full account is in [REPORT.md](REPORT.md).

Separate experiment: [rust-tips/](rust-tips/README.md) measures four Rust build and speed tips.

## What is here

| Path | Content |
|---|---|
| `SPEC.md` | the calculation, its output format, the floating point rules |
| `data/` | checksums of the candles of 7 instruments (453,386 one-minute bars); the candle files themselves are in `candles.zip` |
| `expected/` | the expected results files, for `step` 1 (16,128 units) and `step` 16 (1,008 units) |
| `v/ go/ rust/ c/ objc/ swift/ zig/ nim/ lisp/ blood/` | the implementations, each with its own README, sources and tests |
| `odin/` | the Odin implementation, added after the first run |
| `sources/`, `tools/` | ready-to-build source ZIPs for the Reproduce page, and the script that makes them |
| `v2/` | V again, with no custom parameters (see `REPORT.md`, "V redo") |
| `sweat/` | the Sweat implementation, added after the first run |
| `kujo/` | the Kujo implementation |
| `gleam/ elixir/ ocaml/ moonbit/ typescript/ python/` | the six implementations added on 30 December 2026; timed with `tools/bench-six.sh` |
| `grace/` | the Grace implementation, added on 1 January 2027 |
| `blood-v2/` | second attempt at Blood, with `std.simd`; not ranked with the others |
| `results.json` | the figures of every timing session |
| `bench.sh` | timed clean builds and timed runs |
| `out/bench/` | rows (`builds.tsv`, `builds-warm.tsv`, `runs.tsv`), logs, machine state, binaries (not in git) |

To get the candle files, run `unzip -o candles.zip` at the repository root; it fills `data/`.

To repeat one language alone: [reproduce.html](https://tanguy-salmon.github.io/Low-Go-Fast/reproduce.html) gives a ready-to-build ZIP per language (`sources/`, made by `tools/make-sources.sh`) and the exact commands.

## Two builds per language

- `none`: no optimisation, or the closest the compiler offers.
- `light`: the lightest optimised level the compiler offers. It is `-O1` where that exists (C, Objective-C, Rust, Nim, Blood);
  Go, Swift and Zig have no light level, so their normal optimised build is used. V has only two modes, default and `-prod`:
  the ranked V figure is `-prod` (the first run's `-cc clang -O1` build is not a V mode and is no longer ranked). See the caveats in `RESULTS.md`.

The exact commands are in the `build` function of `bench.sh`.

## Run the benchmark

The builds are made on this Mac; the runs are made on a second, idle Mac, reached as `ssh m1`, that needs no compiler.

```bash
./bench.sh                  # everything: build, push, run on the bench Mac, pull, summary
./bench.sh build            # only the timed builds
./bench.sh push             # copy binaries, libraries, data and script to ~/BenchLanguages on the bench Mac
./bench.sh start            # start the runs there, detached; out/bench/finished appears there at the end
./bench.sh pull             # copy the rows and logs back
./bench.sh summary          # print the table

LANGS="c rust" LEVELS=light ./bench.sh build    # limit a step (it rewrites the rows file: use it for a trial)
REMOTE=othermac THREADS=10 ./bench.sh           # another machine, another thread count
./bench.sh run                                  # run on the machine where it is typed (after `build`)
```

One process runs at a time. A 1-thread run is made once, or 3 times when it lasts under 10 s or is a `light` build; the multi-thread run
is made 3 times. Medians are reported. A run is stopped at 15 minutes. Each output is compared with `cmp` to `expected/step16.txt`.

Two binaries need a library that is not part of macOS: V `none` (`libgc.dylib`) and Lisp (`libzstd.1.dylib`). `bench.sh build`
copies both to `out/bench/lib` and the runs find them through `DYLD_LIBRARY_PATH`; nothing is installed.

## Run one implementation

```bash
<bin> <data_dir> <out_file> <threads> [step]
c/build/light/langbench data out/c.txt 10 16 && cmp out/c.txt expected/step16.txt
```

## Speed settings: what to remember (28 December 2026)

Four Rust tips from a public post, measured in [rust-tips/](rust-tips/README.md) (M5, under load):

| Tip | Theirs | Ours | Verdict |
|---|---|---|---|
| `incremental = true` in a local profile, one-line rebuild | 28 s to under 5 s | 29.6 s to 1.36 s (74,512-line generated crate) | reproduced |
| `sha2` 0.10 `asm` feature | 3.1 s to 0.9 s | 1.78 s to 0.37 s (SHA-256, 500 MB) | reproduced |
| Byte sort before building `BTreeSet<PathBuf>` | about 15% faster | 1321 ms to 424 ms | reproduced, narrow test |
| Read a file instead of starting `git` | 3.89 ms to 0.10 ms | 6.34 ms to 0.029 ms | partly: loose commits only |

- **Rust:** the runtime gain on this backtest comes from opt-level 3 (4.0 s to 3.5 s), not from incremental. See [rust/COMPILER.md](rust/COMPILER.md).
- **Swift:** only `-Ounchecked` helped (4%), and it removes safety checks. Figures are in [RESULTS.md](RESULTS.md). Build times were not measured.
- **Fair comparison:** the optimised Rust and Swift builds are not ranked.
- **Correction:** a 13 to 14% slowdown with incremental, seen on the loaded M5 at opt-level 1, did not show on the idle M1.
- **Project skills:** Rust and Swift skills are in `.claude/skills/`, language servers are enabled in `.claude/settings.json`.
- **Still open:** the post's images and its Blood figures were not checked; the other languages' compiler settings were not explored.
