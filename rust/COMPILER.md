# Rust compiler and Cargo speed settings

Rust 1.101.0, 28 December 2026. **M1** figures: idle bench Mac, median of 3 runs. **M5** figures: build Mac, heavily loaded,
one run each (`../rust-tips/`): indicative only, to be replaced by the repeated runs.

## Faster rebuilds: incremental

Cargo turns incremental compilation off in `release`. Use a separate local profile and ship with the normal one:

```toml
[profile.release-local]
inherits = "release"
incremental = true
```

`cargo build --profile release-local`

| Build (M5) | Clean | Rebuild after a one-line change | Run |
|---|---|---|---|
| generated 74,512-line crate, `release` | 28.1 s | 29.2 s | 2.51 s |
| the same, incremental | 26.6 s | 1.5 s | 2.43 s |
| this crate, `light` | 1.97 s | 0.81 s | 5.07 s |
| this crate, `light` + incremental | 1.48 s | 0.40 s | 5.75 s |

Incremental can change run speed (the last row is 13% slower), so measure before shipping such a binary. On the M1, this
crate built with `release` and `release-local` ran equally fast (3.475 s and 3.476 s).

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

M5, 500 MB folder, `sha2` 0.10.9, same digests: SHA-256 1.84 s to 0.39 s; SHA-512 1.18 s to 0.63 s.

## Not settings, but measured with them (M5)

- Building a `BTreeSet` of 1,000,000 paths: 1,243 ms; with a sort by raw bytes first: 377 ms.
- Asking whether a commit exists: 6.8 ms through a `git` process, under 0.04 ms by reading the loose object. No gain for packed
  or missing objects, and an existence check alone does not prove the object is a commit.

## Not tested

`lto`, `codegen-units`, `target-cpu=native`, profile-guided optimisation, another linker.
