---
name: grace-language
description: Read before writing, building or optimising Grace 0.5.6 (ownership, effects, floating point, threads).
---
# Grace in one page

## Build (tested: grace 0.5.6, arm64 macOS)
- Production: `grace build --release -o app src/main.grace` (`-O3`). Plain `grace build` is `-O0`; never time it.
- No Cargo: one binary. `package.grace` is the manifest; `grace run file.grace -- args` builds and runs.
- Bounds and division-by-zero checks stay on in release, except where the compiler proves them safe. Signed overflow wraps in every build unless `--checked-arith`.
- `--release` fuses `a * b + c` into one FMA, even across statements, and changes the last bits. No switch turns it off.
- No build-mode constant: this port has one entry file per build label.

## Mistakes an LLM makes coming from Rust
- `Vec[i64]`, not `Vec<i64>`. `Vec.new()`, not `Vec::new()`. No `println!`: `println("n=$n ${a.b}")`; `{n}` prints as is, `$$` is a dollar.
- `var`, not `let mut`. Parameters: `x: T` reads, `mut x: T`, `take x: T` moves. Write `f(mut v)`, `f(take v)`.
- `f(v)` to a `mut` parameter also compiles and still mutates `v`. `&v` compiles too: do not write it.
- `let w = v` on a `Vec` or struct does not move or copy: both names see the same value. Use `v.clone()`.
- `o.push(v)` or putting `v` in a field or literal does move it, without `take`.
- No lifetimes. A returned reference lists its sources: `-> ref T of(a, b)`.
- No `Result<T, E>` plumbing by default: `-> T throws str`, `throw`, `f()?`, `f() catch e => fallback`, `check cond else throw "..."`.
- `Option`: `use std.prelude.{Option}`, then `Option.Some(x)` / `Option.None`; patterns are `.Some(x)`, `.None`. A bare `.Some(1)` as a value did not compile.
- `match` on enums is exhaustive; variants are written `.A` in patterns, `E.A` as values.
- No `v.iter().map().sum()` on a `Vec`: write the loop (`for x in v`, `for i in 0..n`). No `v.sort()` either: `use std.sort`, `sort.asc(mut v)`. (`StrVec` has `.sort()`.)
- `v[1..3]` on a `Vec` does not build.
- `i64` and `f64` mix silently (`3 * 1.5` is `4.5`), but `let x: f64 = 1` is an error. Cast with `as` and do not rely on mixing.
- Functions are pure: I/O needs `with fs.Read + fs.Write`. A `caps:` list in `package.grace` must grant it too.
- Fields are private outside their module: `pub` or `pub(read)`.
- Imports: `use std.fs` then `fs.read_text(p)`; `use std.sync.{AtomicI64, Mutex}`; local file `use candles.{Candles}`. No `mod`.
- Closures capture locals by value: `n += 1` on a captured scalar is an error.

## Speed
- Allocate scratch once per worker (`Vec.zeroed(n)`) and pass it as `mut`.
- `requires` on a function states index facts the compiler can use to drop checks; a false one traps.
- Threads: `thread.scope(|s: thread.Scope| { let ok = s.spawn(|| { ... }) })`, `AtomicI64.fetch_add(1)` for the next index, `Mutex.with_lock(|mut x: T| { ... })` for results. Check `ok`.

## Traps
- Give a `bitcast` result its type. `let y = bits.bitcast[f64]()` compiled, then computed with `y` as an integer. Write `let y: f64 = ...`, or return it from an `-> f64` function.
- Bit-exact floats: `hint.black_box` takes `i64` only, so round each product like this:
```grace
use std.hint
@inline
fn rounded(p: f64) -> f64 { hint.black_box(p.bitcast[i64]()).bitcast[f64]() }
```
- `grace check` passing does not mean it builds (`n.to_str()` passes check, fails build). Always `build`. Use `str.from_i64(n)` or `"$n"`.
- `Mutex[Vec[T]]` with `T` imported from another file did not build: wrap the `Vec` in a local struct.
- `--checked-arith` also traps `u64` `*` overflow: use `wrapping_mul` for hashes.
- `fs.read_text` / `read_bytes` on a missing file return empty, not an error: test `fs.is_file` or the size.
- An error leaving `main`, a failed check or `assert` exits 101. `fn main() -> i64` sets the exit code.
- `grace lint` did not report an unused local: do not count on it.
- `grace opt-check` needs Linux.

## Check before saying done
```sh
grace fmt --check src/main.grace   # repeat per file
grace lint src/main.grace          # repeat per file
grace build --release -o app src/main.grace
grace test src/main.grace
grace test src/main.grace --release
cmp out.txt expected.txt           # after -O0 and release, 1 and N threads
```

## Sources
- `grace/README.md`, `grace/src/`, `grace/bugs/`
- Grace 0.5.6 `docs/` (tour, ownership, effects, guide-build, guide-testing) and `STDLIB.md`; https://grace.egoist.dev/
