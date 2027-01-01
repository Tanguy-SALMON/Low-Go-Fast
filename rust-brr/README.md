# rustc-brr on macOS (measured on 1 January 2027)

[rustc-brr](https://github.com/eisbaw/rustc-brr) is a patched rustc and Cargo for faster development builds, with Cranelift as the code generator.
It is a research project, measured by its author on Linux ARM only. Release builds still use LLVM and are not what it changes.

## How it was built here

`build-mac.sh`, on Headstart `02ec0bf`: stage 1, no profile-guided optimisation, no `mold` (it does not exist for macOS). Two changes were needed:
warnings are not errors, and `brr` does not ask for `mold`. The script expects the clones of rustc-brr and Headstart beside it. On the M1, brr's Cargo was also pointed to a copy of OpenSSL. So this is **not** the compiler the author measured.

## The backtest (Apple M1, step 16, median of 3 runs, every output identical)

| Build | 1 thread, s | 8 threads, s | Memory MB | Binary KB | Clean build s |
|---|---|---|---|---|---|
| official rustc 1.101.0, release | 3.55 | 0.67 | 29 | 572 | 0.93 |
| official, dev, opt-level 0 | 39.12 | 8.12 | – | – | 0.75 |
| official, dev, opt-level 3 | 3.59 | 0.68 | – | – | 0.97 |
| brr, Cranelift, opt-level 0 | 46.44 | 9.13 | 29 | 1,139 | 0.63 |
| brr, Cranelift, opt-level 3 | 39.81 | 7.47 | 29 | 1,173 | 0.61 |
| brr, LLVM, opt-level 3 | 3.58 | 0.68 | 29 | 684 | 0.86 |
| C `-O3`, control | 3.58 | 0.67 | 26 | | |

The two official dev rows were timed in a second run, without the C control.

The site shows "Rust · brr" (Cranelift, opt-level 3; debug column: opt-level 0), not ranked.

## The announced speed-ups

Build on the M1 (8 cores, 8 GB), ripgrep `af60c2d` and rust-analyzer `fbe7817`, times as fast as official Rust 1.101.0. Median of 3 full builds and 5 edits.

| | ripgrep announced | ripgrep here | rust-analyzer announced | rust-analyzer here |
|---|---|---|---|---|
| Full build | 3.1x | 1.17x | 3.9x | 1.01x |
| Edit that adds a line in a library | 3.3x | 1.28x | 7.2x | 5.7x |
| Edit inside a line of a library | 5.3x | 1.27x | 8.8x | 8.8x |
| `cargo check` after an edit | 1.87x | 3.7x | 4.4x | 13.5x |

- **After an edit: seen on rust-analyzer** (5.7x against 7.2x, 8.8x as announced, check 13.5x against 4.4x). **Not on ripgrep** (1.28x and 1.27x against 3.3x and 5.3x), except for `cargo check`.
- **Full builds: not seen here.** With the same settings (8 frontend threads, line tables only) and without brr's flags, the compiler built here takes 1.33 to 1.47 times as long as the official one, which hides part of the gain. No `mold`, 8 cores instead of 20, another system.
- **"The same work takes 1.4 times as long":** at opt-level 0, the backtest takes 1.19 times as long as with official Rust (1.12 on 8 threads). At opt-level 3, 11 times as long.

Not checked: ruff and uv; that the programs built from ripgrep and rust-analyzer behave the same; the author's compiler with its profile, on Linux.

Other work was running on the M1 during the builds (load 8 to 26); the variants took turns.

Raw figures: [results/](results/). In order: `time-backtest.sh` (needs the binaries and a C `-O3` build), `claim.sh`, `time-dev.sh`. They expect the toolchains and the binaries in `~/BenchLanguages/brr/`.
