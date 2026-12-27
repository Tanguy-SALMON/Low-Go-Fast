# rust-tips: four Rust speed claims, measured

A public post by a developer who ported about 67,000 lines of Rust to another language listed four fixes found on the way
back. Each one is tested here. Run everything with `./run.sh` (about 12 minutes; numbers also go to `work/results.txt`).

Measured on an Apple M5 (10 cores, 16 GB), rustc and cargo 1.101.0, medians of 5 runs or more, one timing at a time.
The Mac was not idle: other processes of the user were running, so treat differences under about 15% with care.

| Claim | Their number | Our number | Verdict |
|---|---|---|---|
| 1. `incremental = true` in a local profile: rebuild after a one-line change | 28 s to under 5 s | generated crate: 23.6 s to 1.45 s; `rust/`: 0.68 s to 0.37 s | reproduced |
| 2. `sha2` `asm` feature: hash a big folder | 3.1 s to 0.9 s (3.4x), same hashes | 500 MB, SHA-256: 1.87 s to 0.40 s (4.6x); SHA-512: 1.16 s to 0.62 s (1.9x); same hashes | reproduced |
| 3. Byte sort before building `BTreeSet<PathBuf>`: read a million events | about 15% faster | 1326 ms to 425 ms (1M unique paths); 1125 ms to 336 ms (20k unique) | reproduced, larger in this narrow test |
| 4. Read a file instead of starting git | 3.89 ms to 0.10 ms (39x) | loose commit: 6.27 ms to 0.029 ms (about 200x); packed or absent: no gain | partly |

The post's images (which it says hold the exact settings) were not available, so only the text was used.
Its claims about Blood (function splitting, server build, database calls, job queue) were not tested.

## 1. Incremental builds

```toml
[profile.local]
inherits = "release"
incremental = true
```

| | clean build | one-line rebuild | run time |
|---|---|---|---|
| generated, `release` | 27.4 s | 23.6 s | 2.07 s |
| generated, `local` | 26.8 s | 1.45 s | 2.17 s |
| `rust/`, `light` (its shipping profile) | 1.14 s | 0.68 s | 4.95 s |
| `rust/`, `local` | 1.01 s | 0.37 s | 5.63 s |

- The generated code is **one crate** of 74,512 lines in 135 files. A workspace of many crates already skips the crates
  that did not change, so it would gain less. The code is synthetic and repetitive; a real 1,487-line crate (`rust/`)
  gains under 2x, in fractions of a second.
- The local binary is not the shipping binary: incremental splits the crate into more code generation units. It ran 14%
  slower for `rust/` and about 5% slower for the generated crate (within noise). Keep `release` for shipping and for
  benchmarks.
- `rust/build.rs` refuses `opt-level = 3`, so its comparison is `light` (opt-level 1) with and without incremental.
  It was built from a copy in `work/`.
- With `lto` or `codegen-units = 1` in the release profile the gap would differ; we only tested Cargo's defaults.

## 2. sha2 and Apple SHA instructions

```toml
[target.'cfg(all(target_os="macos", target_arch="aarch64"))'.dependencies]
sha2 = { version = "0.10", features = ["asm"] }
```

Resolved version: **sha2 0.10.9** (`Cargo.lock`), with sha2-asm 0.6.4. In the crate's source:

- `src/sha256.rs:19-22`: the aarch64 backend is compiled only with `feature = "asm"`; otherwise `26-28`, software.
- `src/sha512.rs:21-24`: the same for SHA-512.
- At run time it also checks the CPU: `sha2` for SHA-256 (`src/sha256/aarch64.rs:11`), `sha3` for SHA-512
  (`src/sha512/aarch64.rs:7`).
- x86 picks its backend without the feature (`src/sha256.rs:10-18`), which fits "our servers already used theirs".

So the claim holds for 0.10.9 on both algorithms. It says nothing about other major versions. The `asm` feature also
pulls in `sha2-asm`, which needs a C compiler. `run.sh` uses a crate feature instead of the target table so it can build
both variants. Folder: 2000 files of 256 KiB, already in the file cache, one thread. With a cold cache the disk would
reduce the ratio.

## 3. Path ordering

- Byte order and `Path` order differ: `"a-b" < "a/b"` as bytes (`-` is 0x2d, `/` is 0x2f), but `"a/b" < "a-b"` as paths,
  because the component `a` is a prefix of `a-b`. The final set is still in `Path` order: `from_iter` sorts again.
- Why nearly sorted input helps: `BTreeSet::from_iter` collects into a `Vec`, calls the stable `sort()`, then bulk builds
  (`library/alloc/src/collections/btree/set.rs:1468-1479` at tag 1.101.0). That sort detects existing runs; sorted input
  costs N-1 comparisons (`library/core/src/slice/sort/stable/drift.rs:15`). The byte sort does the hard work with a cheap
  comparison and leaves little for the costly one.
- "Compares folder by folder" is only partly true of current std: `compare_components`
  (`library/std/src/path.rs:1072-1102`) first skips the common prefix bytewise, then parses components from the last
  separator before the difference.
- A sort nobody reads is expensive: adding one took the 1M case from 1326 ms to 2588 ms.
- **Same answers, with one catch.** 3000 random inputs of canonical paths gave byte-identical sets. With `//`, `/./` or a
  trailing `/`, sets were still equal as `Path`s, but 1647 of 3000 kept a different *spelling* of some entry: equal paths
  are deduplicated by keeping the last one, and the byte sort changes which is last. This matters if the stored string is
  printed or hashed.
- Our "reading" is only: read a TSV file, split lines, build the set. A real reader does much more per event, which is
  probably why the post's gain is 15% and ours is about 70%.

## 4. Asking whether a commit exists

| commit is | `git cat-file -e` | read the loose object | existence check only |
|---|---|---|---|
| loose | 6.27 ms | 0.029 ms | 0.0044 ms |
| packed | 8.53 ms | 6.61 ms (git fallback) | 8.55 ms (git fallback) |
| absent | 6.70 ms | 8.50 ms (git fallback) | 6.40 ms (git fallback) |

(Differences between the fallback cells are process start-up noise.)

- The post does not say what its "one small file" is. It could be a loose object, a ref, `FETCH_HEAD` or a cache of its
  own. We chose the loose object at `.git/objects/ab/cdef...`, and read its header to check that it says `commit`.
- A bare existence check is wrong for this question: for a **blob** id it answers yes, while git's `^{commit}` answers no.
  Reading the header (needs zlib, here `flate2`) gives the same answers as git for loose, packed, absent and blob.
- The gain exists only while the commit is loose. After `git gc`, and for commits received in a pack, every check still
  starts git. A missing commit always does.
- The time is per check. "Per batch" costs depend on the batch, which the post does not describe.
- Scope: full SHA-1 ids, a normal `.git` directory. A worktree or alternates miss the file and fall back to git.
