# Build settings tried and their measured effect

Unless stated: seconds are Apple M1 compute time, 1 thread, step 16. Sessions differ (each had a C control, 3.72 to 3.88 s), so compare small gaps with care.
Sources: [RESULTS.md](../RESULTS.md), [RESULTS-DETAILS.md](../RESULTS-DETAILS.md), [REPORT.md](../REPORT.md). Advice per language: [skills/](../skills/).
"Debug" is the unoptimised build.

| Language | Setting | 1T s | Effect / note | Skill |
|---|---|---|---|---|
| Odin | `-o:speed` | 3.53 | 8 threads 0.66 | [odin](../skills/odin.md) |
| Odin | `-o:aggressive`; `+ -microarch:apple-m1` | 3.49; 3.52 | no real gain | |
| Odin | `-o:aggressive -no-bounds-check` | 3.40 | removes safety checks | |
| Odin | `-o:minimal` (default) | 32.16 | 9x slower than `speed` | |
| Odin | `-lto:thin` | n/a | did not link (needs `lld`) | |
| Swift | `-O` (release, whole module) | 3.59 | debug: 539.20 | [swift](../skills/swift.md) |
| Swift | `-Ounchecked` | 3.37 | 4% faster, removes safety checks (baseline 3.515 that day) | |
| Swift | `-enforce-exclusivity=unchecked`; `-cross-module-optimization` | 3.515; 3.520 | none | |
| Swift | `--experimental-lto-mode=full` | 3.581 | 2% slower | |
| Objective-C | `-O1`; `-O3` | 3.65; 3.37 | debug: 17.45 | [objc](../skills/objc.md) |
| C | `-O1`; `-O3` | 3.79; 3.62 | debug: 17.60 | [c](../skills/c.md) |
| Zig | ReleaseSafe | 3.65 | debug: 20.12. ReleaseFast/Small not measured | [zig](../skills/zig.md) |
| Rust | opt-level 1; 3 (`release`) | 4.01; 3.54 | debug: 39.11. Another session: 3.933; 3.475 | [rust](../skills/rust.md) |
| Rust | release + `incremental = true` | 3.476 | same run speed; faster rebuilds, see [rust/COMPILER.md](../rust/COMPILER.md) | |
| MoonBit | `--release`; `--debug` | 4.09; 17.06 | | [moonbit](../skills/moonbit.md) |
| Blood | `--opt 1`; `--opt 3` | 4.46; 4.11 | debug (`--dev`): 27.57 | [blood](../skills/blood.md) |
| Lisp | `(speed 1) (safety 1)`; `(speed 3) (safety 1)` | 4.54; 4.54 | no gain; `speed 0`: 6.48 | [lisp](../skills/lisp.md) |
| V (master `e4c91e9`) | `-prod`; default (TinyCC) | 4.69; 61.59 | 13x slower without `-prod` | [v](../skills/v.md) |
| V 0.5.3 | `-prod`; `-prod -nocache`; default | 17.35; 4.74; 72.30 | 0.5.3 `-prod` does not inline `array.get` | |
| V 0.5.3 | `-cc clang -O1` + `@[direct_array_access]` | 3.67 | custom build without bounds checks, not ranked | |
| Nim | `-d:release`, clang `-O1`; `-O3` | 6.23; 4.42 | debug: 43.70 | [nim](../skills/nim.md) |
| Go | default build | 7.93 | debug (`-N -l`): 19.05 | [go](../skills/go.md) |
| Go | `-gcflags=all=-B`; Go 1.26.11; + PGO; + PGO and `-B` | 7.745; 7.792; 7.780; 7.756 | under 1% (baseline 7.778) | |
| OCaml | dune release; dev | 10.00; 9.93 | no flambda, `-O3` not applicable | [ocaml](../skills/ocaml.md) |
| TypeScript | `tsc`, `node` with no flags | 10.55 | no optimisation levels; flags not tried | [typescript](../skills/typescript.md) |
| Grace 0.5.6 | `build --release`; `build` (default, `-O0`) | 10.49; 12.19 | 8 threads 1.75; 2.18 (C control 3.57) | [grace](../skills/grace.md) |
| Sweat 1.2.4 | `build` / `--release` (same binary) | 24.71 | `--no-opt` not run | [sweat](../skills/sweat.md) |
| Sweat 1.2.4 | `--fast-math` | 24.376 | about 1%, changes float rules; `--pgo` does not work on macOS | |
| Sweat `4a638fa` | patched compiler, not a release | 7.36 | not ranked | |
| Elixir | `MIX_ENV=prod mix release` | 66.73 | no optimisation levels; nothing else tried | [elixir](../skills/elixir.md) |
| Gleam | `export erlang-shipment` | 86.94 | no optimisation levels; nothing else tried | [gleam](../skills/gleam.md) |
| Python 3.15.3 | `python3`, default GIL build | 185.94 | 8 threads 186.57; free-threaded and JIT not tried | [python](../skills/python.md) |
| Kujo | two files; one bundled file | 3399.06; 922.09 | 3.7x, identical output. 8 threads 899.39; 380.90. `--auto-jit` no gain, `--jit` crashes (bug, [kujo-issues](kujo-issues.md): it can also give wrong values) | [kujo](../skills/kujo.md) |

## Source changes (not build settings)

| Change | Effect |
|---|---|
| Blood redo with `std.simd` (`blood-v2/`, step table in its [README](../blood-v2/README.md)) | 4.400 to 1.188 s; without `std.simd` 3.148 s. Not ranked |
| Sweat: inner loops of slope and channel moved into small functions | 18.7 to 16.0 s on an M5, load not controlled |

## Stale statements in the sources

- RESULTS.md "Other build settings" says Lisp `(speed 3)` and opt-level 3 for C, Objective-C, Nim and Blood were not tried. Its "Production and debug builds" section has them.
- README.md "Two builds per language" describes the earlier `light` ranking.
