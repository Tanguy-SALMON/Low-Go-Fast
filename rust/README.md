# LangBench backtest in Rust

Implementation of [`../SPEC.md`](../SPEC.md) with the standard library only (Rust 1.101, edition 2024).

## Build

| Label | Optimisation | Command | Binary |
|---|---|---|---|
| `none` | `opt-level = 0` | `cargo build` | `target/debug/langbench` |
| `light` | `opt-level = 1` | `cargo build --profile light` | `target/light/langbench` |

The profiles are in `Cargo.toml`. `build.rs` derives the label printed on stdout from the optimisation level and refuses
any other level. The `none` build keeps the integer overflow checks and debug assertions of Cargo's `dev` profile;
array bounds are checked in both builds.

## Test and check

```bash
cargo test                          # unit tests, and a sparse run compared with ../expected/step1.txt
cargo fmt --check                   # needs the rustfmt component
cargo clippy --all-targets          # needs the clippy component
```

## Run

```bash
target/light/langbench <data_dir> <out_file> <threads> [step]

mkdir -p ../out/rust-light
target/light/langbench ../data ../out/rust-light/step16.txt 10 16
cmp ../out/rust-light/step16.txt ../expected/step16.txt
```

Exit code: 0 on success, 1 on a data or file error, 2 on a wrong command line.

## Layout

| File | Content (SPEC section) |
|---|---|
| `src/main.rs` | command line, timing (1, 9) |
| `src/candles.rs` | loading and exact price parsing (3) |
| `src/indicators.rs` | EMA, ATR, RSI, slope, channel (4) |
| `src/simulation.rs` | signals, exits, trades (5) |
| `src/grid.rs` | settings (6) |
| `src/runner.rs` | units and threads (7) |
| `src/report.rs`, `src/fnv.rs` | results file, summary, hash (8) |
| `src/error.rs` | error type |
| `tests/expected.rs` | end-to-end test of the binary |

Every unit recomputes all its indicators; only the output buffers are reused by a worker. Rust does not fuse
`a * b + c` by itself (only `f64::mul_add` does), so both builds give the same bits.
