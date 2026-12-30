---
name: blood-performance
description: Use before writing, reviewing or speeding up Blood (.blood) code.
---
# Blood in one page
## Build (0.0.22, needs Clang 16+, pre-alpha: no backward compatibility)
- Production: `blood build pkg.main --opt 3 -o bin/app` (release is the default mode). Debug: `--dev` (no optimisation).
- Overflow and bounds checks stay on in both; only `@overflow(wrap)` removes overflow checks.
- Gate: `blood check`, `blood lint`, `blood test`, then `blood build`. Use `--all-errors`: plain `check` can hide messages.
## Mistakes an LLM makes (this is not Rust)
- No `let mut`: `let i: u64 = 0` is already mutable. No `as`: `x.to_u64()`. No `usize`. No `/* */`.
- No imports: full paths (`std.num.max`). No `String`: `str` or `std.bytes.Bytes`. No `.iter()`.
- No `.to_owned()` on `str` (`dot_call`). `Some(x)` is written `.Some(x)`; `u64::MAX` is `std.u64.MAX`.
- Closures are `{ x => x.ok }`, not `|x|`; `Option.map` needs `{ move x => ... }`. Parenthesize a trailing-brace closure in `for`/`if`/`while`/`match` headers.
- `requires`/`ensures` must be pure bool expressions.
- `view_escapes` (the most repeated error here): a view cannot outlive or escape its owner; clone or `move`.
- Pass `f(mut x)` / `f(move x)` explicitly. Order: `fn f(x: T) -> U needs { S } fails { E }`.
- `loop (i: u64 = 0) { ... continue(i + 1) }`: `continue` passes every state variable. `region`, `recur` are reserved.
## Speed (Apple M1, this backtest; profile first: `blood profile ENTRY --lines`, `--static`, `--fn NAME --asm`)
- `--opt 3` against `--opt 1`: 4.46 to 4.11 s.
- Merge passes so dependency chains overlap (EMAs, ATR, RSI in one loop; max and min in one scan).
- Hot running values in plain `f64` locals, not a struct (the struct went through memory every bar).
- `std.simd.f64x4.load_slice`/`store_slice` for independent windows: a rewrite at `--opt 1` went 4.40 to 1.19 s, 3.15 s without SIMD.
- Slice columns once before the loop; test the rarest condition first.
- Borrow, do not clone: `v[i]`, `get_view`, `m.get_view(k)`. `Vec.get`, `slice`, `filter`, `Map.get/keys/values` clone.
- Reuse buffers (`clear()`, `Vec.with_capacity`). Avoid `v.remove(0)` in loops.
- To try, not measured here: `--lto thin`, `--pgo generate` then `--pgo use=`, `@inline(always)`.
## Traps
- `+ - *` trap on overflow (use `wrapping_add` for hashes); integer conversions never trap, they wrap: clamp first.
- `v[i]` traps; `v.get(i)` fails and clones; `v.get_view(i)` borrows.
- `std.simd.f64x4.fma` changes results where exact output matters.
- `std.Map`/`Set` hashing is unseeded: `std.SecureMap` for untrusted keys.
- Pool runs at most as many workers as CPUs; `run_workers` at most 64. No guaranteed tail calls: use `loop`.
- Plugins (`--emit cdylib`, dlopen): exports are non-generic, no `fails`; a trap returns 0, check `blood_last_trap_code()` on the same thread.
- Plugins: list the symbol in `package.blood`; macOS keeps the library mapped after `dlclose`; load each version under a new file name.
## Check before saying done
```sh
# `blood test` exits non-zero if the package has no test
blood check --all-errors && blood lint && blood test && blood build pkg.main --opt 3 -o bin/app
```
- Compare real output with the expected one; a failed build leaves the old binary in place.
## Sources
- `blood/`, `blood-v2/README.md`, `plugins/blood/`, `REPORT.md`, `RESULTS.md`, `language.html`
- `blood guide traps|perf|ffi`, bundled skill and `traps.md` (0.0.22)
- https://raw.githubusercontent.com/anomalyco/blood/v0.0.22/docs/guide/ffi.md
