# Rust compiler and Cargo speed settings

Rust 1.101.0, 28 December 2026. **M1** figures: idle bench Mac, median of 3 runs. **M5** figures: build Mac, under load, medians of
5 runs or more (`../rust-tips/`).

## Faster rebuilds: incremental

Cargo turns incremental compilation off in `release`. Use a separate local profile and ship with the normal one:

```toml
[profile.release-local]
inherits = "release"
incremental = true
```

`cargo build --profile release-local`

| Build (M5) | Clean | Rebuild after a one-line change |
|---|---|---|
| generated 74,512-line crate, `release` | 27.7 s | 29.6 s |
| the same, incremental | 26.1 s | 1.36 s |
| this crate, `release` | 1.09 s | 0.73 s |
| this crate, `release` + incremental | 0.97 s | 0.34 s |

Run speed: on the M1 this crate ran equally fast with and without incremental, at opt-level 3 (3.475 s and 3.476 s) and at
opt-level 1 (3.962 s and 3.930 s). A slowdown of 13 to 14% seen in single or loaded M5 runs at opt-level 1 did not show there.
Keep shipping the normal `release` profile and measure your own program.

## Faster program: optimisation level

| Profile (M1) | 1 thread | 8 threads |
|---|---|---|
| `light` (opt-level 1, the ranked build) | 3.933 s | 0.757 s |
| `release` (opt-level 3) | 3.475 s | 0.669 s |

All outputs were identical to `../expected/`.

## `sha2` 0.10 on Apple silicon

Only for projects that hash; this crate has no dependencies.

```toml
[target.'cfg(all(target_os="macos", target_arch="aarch64"))'.dependencies]
sha2 = { version = "0.10", features = ["asm"] }
```

M5, 500 MB folder, `sha2` 0.10.9, same digests: SHA-256 1.78 s to 0.37 s; SHA-512 1.38 s to 0.62 s.

## Not settings, but measured with them (M5)

- Paths in a `BTreeSet`: reading a million events took 1,321 ms; with a sort by raw bytes first: 424 ms.
- Asking whether a commit exists: 6.3 ms through a `git` process, 0.03 ms by reading the loose object. No gain for packed
  or missing objects, and an existence check alone does not prove the object is a commit.

## Not tested

`lto`, `codegen-units`, `target-cpu=native`, profile-guided optimisation, another linker.
