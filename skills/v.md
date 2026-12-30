---
name: v-performance
description: Read before writing, building or optimising V (vlang) code, including plugins (shared libraries).
---
# V in one page
## Build (tested: master e4c91e9, version string 0.5.3)
- Production: `v -prod -o app .` (C compiler at `-O3`, LTO, `-fwrapv`; bounds checks kept). Debug/dev: `v -o app .` (bundled TCC, very slow program).
- Do not use the 0.5.3 release for speed: `-prod` there does not inline `array.get` (17.35 s vs 4.69 s on master, Apple M1). Workaround on 0.5.3: add `-nocache` (4.74 s).
- `-check-overflow` traps integer overflow (off by default). `-fast-math` breaks IEEE results: avoid in money or science.
- `-cflags -march=native` ties the binary to this CPU.
## Mistakes an LLM makes (old or Go-like V)
- `byte` is removed: `u8`. Module `json` is removed: `json2`. `os.execute`/`os.system` are deprecated: `os.exec(['cmd', 'arg'])`.
- `int` is now pointer-sized (64-bit on arm64): use `i32` where layout matters (C ABI, files). `isize`/`usize` deprecated.
- `-usecache` is gone (module cache is default).
- Deprecations are warnings, and `-prod` turns warnings into errors: build `-prod` early.
- Mutation is explicit: `mut x`, and `mut` again at the call: `fill(mut ind)`.
- `stdatomic.AtomicVal.add` returns the value BEFORE the addition (a real test panic here); `stdatomic.add_u64` returns the value AFTER.
- Synthetic test data must actually trigger the logic (a test here asserted `trades > 0` and got 0).
## Speed
- Preallocate: `[]f64{len: n}` for scratch once per worker; `[]thread{cap: n}` before `<<`.
- Threads: `spawn job.work()` collected in `[]thread`, then `.wait()`; hand out work with `stdatomic`; `@[heap]` on the shared struct; one result slot per unit.
- Profile first. Then only if needed: `@[inline]` on small hot functions, `@[direct_array_access]` (removes bounds checks: validate indices yourself; ask before using), `_likely_`/`_unlikely_`, PGO.
- Fused multiply-add: clang fuses only inside one expression by default; keep each product in its own variable.
- `error_sentinel` avoids an allocation per error on hot paths.
## Traps
- Struct named with one capital letter (+ digit): `T`, `S`, `S2`: copying a `mut` parameter reads garbage, no error. Use longer names.
- `-live`: a capturing closure inside a `@[live]` function crashes.
- macOS: each ended thread keeps about 16 KB: reuse workers, do not spawn per task.
- `${x:.6f}` rounds differently from `strconv.format_fl` and C: not for exact output.
- A string slice is not guaranteed 0-terminated: `.clone()` before passing to C.
- Plugins: need Apple's command line tools (bundled TCC does not link shared libraries); add `@[export: 'name']`, otherwise the C name is module-prefixed.
- Plugins (macOS): never unloaded; host aborts at the 255th load (509th with `-gc none`). Load a copy under a new name.
- Plugins: a panic ends the host (host `recover()` cannot see it); allocating plugins must be called from the loading thread unless `-gc none`.
## Check before saying done
```sh
v fmt -diff . && v vet -W .
v test .
v -prod -o app .
```
- `v -race` for data races. Run the `-prod` binary on real data and compare output.
## Sources
- v2/README.md, v2/, V-ISSUES.md, REPORT.md, RESULTS.md, RESULTS-DETAILS.md, plugins/v/meta.json, make.sh
- https://docs.vlang.io/performance-tuning.html , https://docs.vlang.io/v-and-c.html , `v help build-c`
- https://github.com/vlang/v/blob/e4c91e9c227b82dda5ea5ab5d3fbeea77b68dc51/CHANGELOG.md
