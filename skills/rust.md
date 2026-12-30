---
name: rust-performance
description: Read before writing, building or optimising Rust (Cargo, edition 2024).
---
# Rust in one page

## Build (tested: rustc and cargo 1.101.0, arm64 macOS)
- Production: `cargo build --release` (opt-level 3). Bounds checks on; integer overflow checks OFF (wraps silently).
- To keep overflow checks: `overflow-checks = true` in `[profile.release]`.
- Debug: `cargo build` (opt-level 0, overflow checks and debug assertions on). Never time it.
- Fast local rebuilds, not for shipping:
```toml
[profile.release-local]
inherits = "release"
incremental = true
```

## Mistakes an LLM makes (edition 2021 habits, errors or warnings in 2024)
- `extern "C" { }` must be `unsafe extern "C" { }`.
- `#[no_mangle]`, `#[export_name]`, `#[link_section]` must be `#[unsafe(no_mangle)]` etc.
- Inside an `unsafe fn`, unsafe operations still want an `unsafe { }` block (warns).
- `&` / `&mut` to a `static mut` is denied by default: use atomics, `Mutex` or `OnceLock`.
- `gen` is a reserved word: not an identifier.

## Speed
- opt-level 3, not 1: 3.475 s against 3.933 s (1 thread, Apple M1).
- Incremental: same run speed; rebuild after one line 0.86 s to 0.31 s (build Mac under heavy load).
- Reuse `Vec` buffers per worker; no allocation in the hot loop.
- `std::thread::scope` to lend data to workers, each with its own `&mut` result slot.
- `sha2` 0.10 users on Apple silicon: feature `asm` took SHA-256 of 500 MB from 1.78 s to 0.37 s (Apple M5).
- `lto`, `codegen-units = 1`, `target-cpu=native`, PGO: not measured here; measure before adding.

## Traps
- No automatic fused multiply-add; `f64::mul_add` changes the bits.
- `f64` is not `Ord`: sort with `total_cmp`.
- Release arithmetic wraps: use `checked_*`, `wrapping_*` or `saturating_*` to state intent.

## Plugins (tested here)
- `crate-type = "cdylib"`, `extern "C"`/`"C-unwind"` + `#[unsafe(no_mangle)]`; no `String`, `Vec` or Rust struct across the boundary.
- Each plugin catches its own panics (`catch_unwind`): a host with its own std aborted on a foreign panic.
- A plugin that carries std is never unloaded: load a private copy under a new name, or the old code keeps answering.
- A segfault kills the host: use a child process for untrusted code.

## Check before saying done
```sh
cargo build --release && cargo test
cargo clippy --all-targets && cargo fmt --check   # needs those rustup components
cmp out.txt expected.txt    # after 1-thread and N-thread runs
```

## Sources
- `rust/README.md`, `rust/COMPILER.md`, `rust/Cargo.toml`, `rust-tips/README.md`, `RESULTS-DETAILS.md`, `plugins/rust/`
- https://doc.rust-lang.org/cargo/reference/profiles.html
- https://doc.rust-lang.org/edition-guide/rust-2024/ (unsafe-extern, unsafe-attributes, unsafe-op-in-unsafe-fn, static-mut-references, gen-keyword)
