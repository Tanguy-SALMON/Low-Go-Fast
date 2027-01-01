# Build variants per language

Study of 1 January 2027: what could sit beside each ranked build, as "Rust · tuned", "Rust · brr" and "Go · PGO" do.
Measured figures come from different sessions: compare them only with the baseline of their own source. "Not measured" means only that the toolchain or its documentation offers it.


## Rust

| Variant | 1 thread s | 8 threads s | Interest | Source or cost | Note |
|---|---|---|---|---|---|
| tuned (opt-level 3 + incremental) - restore | 3.476 | 0.669 | high | RESULTS-DETAILS.md:28 (and :13; RESULTS.md:37) | Back on the site since 1.31.0; ties with plain release when timed side by side. |
| brr (Cranelift, opt-level 3) | 39.81 | 7.47 | high | rust-brr/README.md:19 | Already on the site and can sit beside tuned; brr with LLVM gave 3.58 / 0.68 (rust-brr/README.md:20), with official release 3.55 / 0.67 in that run (:15). |
| PGO | – | – | high | not measured: about 15 min; rustup component add llvm-tools-preview | Officially supported, same source and same safety checks. |
| fat LTO + codegen-units=1 | – | – | medium | not measured: about 10 min; nothing to install | The usual release tuning, listed as not tested (rust/COMPILER.md, 'Not tested'); target-cpu=native could be added but is likely a no-op on M1. |
| release + overflow-checks=on | – | – | medium | not measured: about 10 min; nothing to install | Matches the overflow checks Swift and Zig keep |

## C

Measured since: FTLC 0.6.1, see [ftlc/](../ftlc/README.md).

| Variant | 1 thread s | 8 threads s | Interest | Source or cost | Note |
|---|---|---|---|---|---|
| clang -O1 (light) | 3.79 | 0.72 | low | RESULTS-DETAILS.md:84 | Earlier ranked build; production -O3 is 3.62 / 0.68 (RESULTS.md:68), another session. |
| clang -O3 + PGO | – | – | high | not measured: about 15 min; nothing (xcrun llvm-profdata is present) | Standard production step with the installed toolchain. |
| GCC -O3 | – | – | high | not measured: about 30 min; brew install gcc | The obvious second compiler; keep -ffp-contract=off and check the output. |
| clang -O3 -flto | – | – | medium | not measured: about 10 min; nothing | Inlines across source files. |
| clang -O3 -mcpu=apple-m1 | – | – | low | not measured: about 10 min; nothing | Apple clang already targets Apple silicon, so little change is expected. |

## Objective-C

| Variant | 1 thread s | 8 threads s | Interest | Source or cost | Note |
|---|---|---|---|---|---|
| clang -O1 (light) | 3.65 | 0.68 | low | RESULTS-DETAILS.md:85 | Earlier ranked build; production -O3 is 3.37 / 0.62 (RESULTS.md:66), another session. |
| clang -O3 + PGO | – | – | high | not measured: about 15 min; nothing | Supported by the installed Apple clang. |
| clang -O3 -flto | – | – | medium | not measured: about 10 min; nothing | Cross-file inlining with no source change. |
| clang -Os | – | – | low | not measured: about 10 min; nothing | Apple's usual size-oriented release setting. |

## Swift

| Variant | 1 thread s | 8 threads s | Interest | Source or cost | Note |
|---|---|---|---|---|---|
| -Ounchecked | 3.373 | 0.648 | high | RESULTS-DETAILS.md:41 | 4% faster than 3.515 in the same session, but removes safety checks, so label it. |
| full LTO | 3.581 | 0.692 | low | RESULTS-DETAILS.md:44 | 2% slower than the baseline. |
| cross-module optimisation | 3.520 | 0.678 | low | RESULTS-DETAILS.md:43 | No effect; exclusivity unchecked also gave none (3.515, :42). |
| -O + PGO | – | – | high | not measured: about 20 min; nothing | The installed compiler has the flags; not tried here. |
| -Osize | – | – | medium | not measured: about 10 min; nothing | An official release mode that keeps safety checks. |

## Zig

| Variant | 1 thread s | 8 threads s | Interest | Source or cost | Note |
|---|---|---|---|---|---|
| ReleaseFast | – | – | high | not measured: about 15 min; nothing, but main.zig refuses this mode with compileError, so that line must change | The best known Zig variant; removes safety checks. |
| ReleaseSafe, self-hosted backend (-fno-llvm) | – | – | low | not measured: about 15 min; nothing; may fail to build on aarch64 | A second backend, like Rust's Cranelift; its support for this target was not checked. |
| ReleaseSmall | – | – | low | not measured: about 15 min; nothing, same compileError to change | Size-oriented, safety checks off. |

## Odin

| Variant | 1 thread s | 8 threads s | Interest | Source or cost | Note |
|---|---|---|---|---|---|
| -o:aggressive | 3.486 | 0.666 | medium | RESULTS-DETAILS.md:216 | About 1% over the ranked -o:speed (3.534, :215). |
| -o:aggressive -no-bounds-check | 3.403 | 0.639 | high | RESULTS-DETAILS.md:218 | The unchecked variant, comparable to Swift -Ounchecked. |
| -o:minimal (default) | 32.155 | 6.330 | medium | RESULTS-DETAILS.md:219 | Shows what the default build costs, 9x slower. |
| -o:aggressive -microarch:apple-m1 | 3.521 | 0.661 | low | RESULTS-DETAILS.md:217 | No real gain. |
| -o:speed -lto:thin | – | – | low | not measured: about 20 min; brew install lld (it did not link without it) | Tried once and failed to link. |

## V

| Variant | 1 thread s | 8 threads s | Interest | Source or cost | Note |
|---|---|---|---|---|---|
| V 0.5.3 release, stock -prod | 17.40 | 3.57 | high | REPORT.md:635 | It is what someone installing the release gets, against 4.69 ranked on master; M1, its own session (C 3.79), 0.5.3 compiler bug. |
| V 0.5.3 -prod -nocache | 4.74 | – | medium | notes/optimisation.md:27 | Official release with one flag that avoids the bug; only the 1-thread figure is recorded here. |
| default build, bundled TCC (master) | 61.59 | – | medium | notes/optimisation.md:26 | Shows the other backend, 13x slower; it is a debug build and belongs in that view (0.5.3: 72.33 / 13.32, REPORT.md:634). |
| unchecked: clang -O1 + @[direct_array_access] | 3.67 | 0.69 | low | REPORT.md:633 | Older source tree (v/), -O1 and no bounds checks, another session: not comparable with the ranked build without a re-run on v2/. |
| master -prod + PGO (clang) | – | – | high | not measured: About 20 min; nothing to install (V master in ~/.local/v-master, llvm-profdata via xcrun). | Keeps the safety checks; gain unknown. |

## Nim

| Variant | 1 thread s | 8 threads s | Interest | Source or cost | Note |
|---|---|---|---|---|---|
| -d:release at clang -O1 | 6.23 | 1.18 | low | RESULTS.md:42 | Former ranked build; the production build is now -O3 at 4.42 / 0.82 (RESULTS.md:70). |
| debug build | 43.70 | 8.52 | low | notes/optimisation.md:29 | Debug view only; 8-thread figure from the no-optimisation table in RESULTS-DETAILS.md, earlier session. |
| -d:danger, clang -O3 | – | – | high | not measured: About 10 min; nothing to install. | The documented unchecked mode; would need a label saying all runtime checks are off. |
| -d:release -O3 + PGO | – | – | high | not measured: About 20 min; nothing to install. | Keeps checks and may narrow the gap with C; gain unknown. |
| -d:release -O3 -d:lto | – | – | medium | not measured: About 10 min; nothing to install. | One documented switch, checks kept. |

## Go

| Variant | 1 thread s | 8 threads s | Interest | Source or cost | Note |
|---|---|---|---|---|---|
| Go 1.26.11 + PGO | 7.780 | 1.332 | low | RESULTS-DETAILS.md:53 | Under 1% from the 7.778 baseline of the same session. |
| no bounds checks (-gcflags=all=-B) | 7.745 | 1.321 | low | RESULTS-DETAILS.md:51 | No real gain. |
| debug (-N -l) | 19.05 | 3.44 | low | notes/optimisation.md:30 | Debug view only; 8-thread figure from the no-optimisation table in RESULTS-DETAILS.md. |
| TinyGo (LLVM backend) -opt=2 | – | – | medium | not measured: About 30 to 45 min; install TinyGo (not present); threads and stdlib support for this program not checked. | The only other backend likely to change Go's figure; it may not build or may not run 8 threads. |

## Blood

| Variant | 1 thread s | 8 threads s | Interest | Source or cost | Note |
|---|---|---|---|---|---|
| vector rewrite (std.simd), --opt 1 | 1.188 | 0.255 | high | blood-v2/README.md:61 | Large gain, but explicit vectors that no other language used, so shown and not ranked. |
| rewrite without std.simd, --opt 1 | 3.148 | 0.613 | medium | RESULTS-DETAILS.md:12 | Like-for-like source rework, but a development variant that is not delivered; old version was 4.400 in that session. |
| debug (--dev) | 27.57 | 5.38 | low | notes/optimisation.md:24 | Debug view only; 8-thread figure from the no-optimisation table in RESULTS-DETAILS.md. |
| --opt 3 --lto thin + PGO | – | – | high | not measured: About 20 min; nothing to install (Blood 0.0.22). | Keeps checks on top of the ranked 4.11; gain unknown. |

## Lisp

| Variant | 1 thread s | 8 threads s | Interest | Source or cost | Note |
|---|---|---|---|---|---|
| (speed 1) (safety 1) | 4.54 | 0.86 | low | RESULTS.md:40 | Same time as the ranked (speed 3) build (RESULTS.md:71). |
| debug (speed 0) (debug 1) | 6.48 | 1.25 | low | notes/optimisation.md:25 | Debug view only; still native code. |
| (speed 3) (safety 0) | – | – | high | not measured: About 10 min; nothing to install (one policy line in lisp/build.lisp). | The unchecked variant; would need a label saying checks are off. |
| SBCL block compilation | – | – | medium | not measured: About 20 min; nothing to install. | Documented whole-file optimisation that keeps safety 1; gain unknown. |
| ECL (compiles through C) | – | – | low | not measured: About 60 min; install ECL; SBCL-specific threads and types would need porting. | A second implementation, but it needs source changes. |

## Sweat

| Variant | 1 thread s | 8 threads s | Interest | Source or cost | Note |
|---|---|---|---|---|---|
| patched compiler 4a638fa | 7.36 | 1.46 | high | RESULTS-DETAILS.md:15 | 3.4x faster than 1.2.4 (24.72) in the same session, but not an official release. |
| 1.2.4 --fast-math | 24.376 | 4.616 | low | RESULTS-DETAILS.md:55 | About 1% and it changes float rules. |
| 1.2.4 --no-opt (debug) | – | – | low | not measured: About 10 min; nothing to install (~/.local/sweat). | Only fills the debug view; --pgo is recorded as not working on macOS (RESULTS-DETAILS.md). |

## Kujo

| Variant | 1 thread s | 8 threads s | Interest | Source or cost | Note |
|---|---|---|---|---|---|
| second version, --jit (experimental) | 103.6 | 23.1 | high | kujo-v2/README.md:11 | Different source (loops tiled by hand) and an experimental flag that can give wrong values, so shown and not ranked. |
| first version bundled into one file | 922.09 | 380.90 | high | RESULTS-DETAILS.md:57 | Same code and default VM, identical output, 3.7x faster; one run each. |
| --interpreter (tree walker) | – | – | low | not measured: About 10 min of work plus an unattended run likely over 1 hour; nothing to install. | Documented second runtime, expected to be much slower. |

## OCaml

| Variant | 1 thread s | 8 threads s | Interest | Source or cost | Note |
|---|---|---|---|---|---|
| flambda switch, -O3 | – | – | high | not measured: About 20 min; needs a second opam switch with ocaml-option-flambda (compiler built from source). | The only real optimiser level OCaml has; the current switch is vanilla, where -O3 is silently ignored (skills/ocaml.md). |
| -unsafe (no bounds checks) | – | – | medium | not measured: About 5 min; nothing to install. | Same code with bounds and zero-divisor checks removed; label it unchecked and keep it unranked. |
| dune dev profile (debug view) | 9.93 | 1.79 | low | RESULTS.md:72 | 30 December production/debug session on the M1; equal to release (10.00 / 1.80), so it shows nothing new. |
| bytecode (ocamlc) | – | – | low | not measured: About 10 min; nothing to install (the clock C stub needs a bytecode link). | A native-versus-interpreter contrast, not a speed gain. |

## MoonBit

| Variant | 1 thread s | 8 threads s | Interest | Source or cost | Note |
|---|---|---|---|---|---|
| release with C flags -O3 (then PGO) | – | – | high | not measured: About 15 min for -O3, 30 min with PGO; nothing to install. I have not checked that moon passes these flags through. | moon's release compiles the generated C with cc -O2, so a higher level and PGO are untried; check -ffp-contract=off and the output. |
| unchecked array access (unsafe_get) | – | – | medium | not measured: About 20 min; nothing to install, source copy edited in the hot loops. | Shows the cost of bounds checks, but it changes the source, so it stays unranked. |
| LLVM backend (experimental) | – | – | medium | not measured: About 20 min; may need a nightly toolchain (not checked that the installed one has it). | A different code generator from the C route. |
| --debug (debug view) | 17.06 | 3.10 | low | RESULTS.md:73 | 30 December production/debug session on the M1; 4x the release build. |
| wasm-gc or js target | – | – | low | not measured: About 1 h; nothing to install, but file IO and app/threads.c must be replaced, and 8 threads would likely be lost. | It needs a port of the program's host layer. |

## TypeScript

| Variant | 1 thread s | 8 threads s | Interest | Source or cost | Note |
|---|---|---|---|---|---|
| Bun (JavaScriptCore) | – | – | high | not measured: About 10 min; install bun. | A different JIT engine running the same emitted files; its worker_threads and SharedArrayBuffer support must be confirmed by output comparison. |
| Deno (V8) | – | – | medium | not measured: About 10 min; install deno. | Popular runtime, but the same V8 engine as Node, so a close figure is likely. |
| AOT native (Perry) | – | – | medium | not measured: About 30 min or more; install Perry; support for worker_threads and SharedArrayBuffer is not verified. | The only JIT-versus-AOT comparison without rewriting, if it can build the program at all. |
| Node with --turbolev | – | – | low | not measured: About 10 min; nothing to install. | The flag exists in the installed Node and swaps the top compiler tier; experimental. |
| Node --jitless (interpreter only) | – | – | low | not measured: About 10 min plus run time; nothing to install. | Shows what the JIT is worth; a debug-style view. |

## Elixir

| Variant | 1 thread s | 8 threads s | Interest | Source or cost | Note |
|---|---|---|---|---|---|
| release with a larger process heap (+hms) | – | – | high | not measured: About 15 min (two or three sizes); nothing to install. | Peak memory of 715 MB suggests GC weighs here (not profiled); a VM flag only, no source change. |
| BEAM without JIT (emulator) | – | – | medium | not measured: About 25 min; build a second OTP 29.2.1 with --disable-jit. | JIT versus interpreter on the same bytecode; it will be slower. |
| @compile inline on hot functions | – | – | low | not measured: About 15 min; nothing to install, source copy edited. | The only compile-time speed option besides the JIT; gain unknown. |
| Nx with EXLA (XLA compiled) | – | – | low | not measured: About 1 h or more; Hex packages nx and exla with XLA binaries, numeric code rewritten. | It is a different program, and bit-exact output is doubtful. |

## Gleam

| Variant | 1 thread s | 8 threads s | Interest | Source or cost | Note |
|---|---|---|---|---|---|
| JavaScript target on Node | – | – | high | not measured: About 45 min; nothing to install, but the Erlang @external functions (file IO, arrays, workers) need JavaScript versions and the 64-bit hash needs care. | Gleam's other official target, on V8 instead of the Erlang VM. |
| shipment with a larger process heap (+hms) | – | – | medium | not measured: About 15 min; nothing to install. | Peak memory of 683 MB suggests GC weighs here (not profiled); VM flag only. |
| JavaScript target on Bun | – | – | medium | not measured: About 10 min after the Node port; install bun. | Second JavaScript runtime supported by gleam.toml. |
| BEAM without JIT (emulator) | – | – | low | not measured: About 10 min once the Elixir no-JIT OTP exists (25 min otherwise). | Debug-style view only. |

## Python

| Variant | 1 thread s | 8 threads s | Interest | Source or cost | Note |
|---|---|---|---|---|---|
| PyPy 3.11 (tracing JIT) | – | – | high | not measured: About 10 min; already installed, and the sources compile under it (not run). | Likely the largest gain with unchanged sources; check the output byte for byte. |
| free-threaded 3.15.2, 8 threads | 223.1 | 57.8 | high | RESULTS.md:207 | python-fast session (M1, step 16, CPython 3.15.2, C control 3.58-3.61 s), not the ranked 3.15.3 session; threads finally scale. |
| Cython, GIL (sources unchanged) | 185.7 | 186.4 | medium | RESULTS.md:210 | Same python-fast session; only 2% under interpreted (189.9), and 39.3 s with 8 processes, which is a changed program (run_mp.py; interpreted 40.6, RESULTS.md:206). |
| mypyc with type annotations | – | – | high | not measured: About 30 min; uv and mypyc as in python-fast/build.sh, annotated copy of all hot modules. | An annotated indicator module alone ran 11.2 s against 18.8 s (step 96, M5); the measured unannotated mypyc was 237.0 s (RESULTS.md:208). |
| CPython JIT (PYTHON_JIT=1), 3.15.2 | – | – | medium | not measured: About 10 min; the installed 3.15.2 GIL build enables it (the ranked 3.15.3 build has no JIT). | One environment variable, same sources; still experimental. |

## Go with profile-guided optimisation, measured on 1 January 2027

Go 1.23.6, the ranked compiler, with a profile of one run of the same test (step 16, 1 thread). Apple M1, 3 rounds, outputs identical, C `-O3` as control.

| Build | 1 thread s | 8 threads s |
|---|---|---|
| `go build` | 7.83 | 1.35 |
| `go build -pgo=...` | 7.83 | 1.38 |

No gain. Raw figures: [data/go-pgo.txt](data/go-pgo.txt).
