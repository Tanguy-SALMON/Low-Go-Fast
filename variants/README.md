# Build variants

Other compilers, flags and modes of programs already on the site. Not ranked. Apple M1, step 16, median of 3
alternating rounds in one session, compute time. Every binary was built on an Apple M5 and gave output
byte-identical to `expected/step16.txt` at 1 and 8 threads. "unchecked" means safety checks were removed.
Build times were not measured on an idle machine, so they are not given. PGO: trained with one step-16 run on
1 thread, on the same data as the timed run, which favours PGO. Commands are shortened: paths are left out.

| Variant | Compiler | Command | 1 thread s | 8 threads s | Note |
| --- | --- | --- | --- | --- | --- |
| C LLVM clang -O3 PGO | LLVM clang 23.1.8 | `clang -std=c17 -ffp-contract=off -pthread -D_POSIX_C_SOURCE=200809L -DBUILD_LABEL='"light"' -Ic/include c/src/*.c -O3 + profile (see below)` | 3.415 | 0.640 |  |
| C Apple clang -O3 PGO | Apple clang 21.0.0 | `clang -std=c17 -ffp-contract=off -pthread -D_POSIX_C_SOURCE=200809L -DBUILD_LABEL='"light"' -Ic/include c/src/*.c -O3 + profile (see below)` | 3.450 | 0.635 |  |
| C Apple clang -O3 (reference) | Apple clang 21.0.0 | `clang -std=c17 -ffp-contract=off -pthread -D_POSIX_C_SOURCE=200809L -DBUILD_LABEL='"light"' -Ic/include c/src/*.c -O3` | 3.586 | 0.672 |  |
| C LLVM clang -O3 -flto | LLVM clang 23.1.8 | `clang -std=c17 -ffp-contract=off -pthread -D_POSIX_C_SOURCE=200809L -DBUILD_LABEL='"light"' -Ic/include c/src/*.c -O3 -flto` | 3.591 | 0.685 |  |
| C LLVM clang -O3 | LLVM clang 23.1.8 | `clang -std=c17 -ffp-contract=off -pthread -D_POSIX_C_SOURCE=200809L -DBUILD_LABEL='"light"' -Ic/include c/src/*.c -O3` | 3.592 | 0.690 |  |
| C Apple clang -O3 -flto | Apple clang 21.0.0 | `clang -std=c17 -ffp-contract=off -pthread -D_POSIX_C_SOURCE=200809L -DBUILD_LABEL='"light"' -Ic/include c/src/*.c -O3 -flto` | 3.619 | 0.676 |  |
| C Apple clang -O2 | Apple clang 21.0.0 | `clang -std=c17 -ffp-contract=off -pthread -D_POSIX_C_SOURCE=200809L -DBUILD_LABEL='"light"' -Ic/include c/src/*.c -O2` | 3.654 | 0.672 |  |
| C GCC -O3 PGO | GCC 16.2.0 | `gcc-16 -std=c17 -ffp-contract=off -pthread -D_POSIX_C_SOURCE=200809L -DBUILD_LABEL='"light"' -Ic/include c/src/*.c -O3 + profile (see below)` | 3.755 | 0.701 |  |
| C GCC -O3 -flto | GCC 16.2.0 | `gcc-16 -std=c17 -ffp-contract=off -pthread -D_POSIX_C_SOURCE=200809L -DBUILD_LABEL='"light"' -Ic/include c/src/*.c -O3 -flto` | 3.781 | 0.704 |  |
| C GCC -O3 | GCC 16.2.0 | `gcc-16 -std=c17 -ffp-contract=off -pthread -D_POSIX_C_SOURCE=200809L -DBUILD_LABEL='"light"' -Ic/include c/src/*.c -O3` | 3.795 | 0.710 |  |
| C Apple clang -Os | Apple clang 21.0.0 | `clang -std=c17 -ffp-contract=off -pthread -D_POSIX_C_SOURCE=200809L -DBUILD_LABEL='"light"' -Ic/include c/src/*.c -Os` | 3.825 | 0.715 |  |
| C Apple clang -O0 | Apple clang 21.0.0 | `clang -std=c17 -ffp-contract=off -pthread -D_POSIX_C_SOURCE=200809L -DBUILD_LABEL='"light"' -Ic/include c/src/*.c -O0` | 17.605 | 3.176 |  |
| C TinyCC (report.c changed) | tcc 0.9.28rc (ec246b34) | `tcc -std=c17 -ffp-contract=off -pthread -D_POSIX_C_SOURCE=200809L -DBUILD_LABEL='"light"' -Ic/include c/src/*.c` | 18.634 | 3.421 | __int128 replaced by two 64-bit halves |
| Odin -o:aggressive -no-bounds-check (unchecked) | Odin dev-2026-12 (0cb00f8) | `odin build odin/src -o:aggressive -no-bounds-check -define:BUILD=aggressive-nobounds` | 3.352 | 0.631 |  |
| Odin -o:aggressive | Odin dev-2026-12 (0cb00f8) | `odin build odin/src -o:aggressive -define:BUILD=aggressive` | 3.457 | 0.649 |  |
| Odin -o:speed (ranked) | Odin dev-2026-12 (0cb00f8) | `odin build odin/src -o:speed -define:BUILD=speed` | 3.482 | 0.650 |  |
| Odin -o:size | Odin dev-2026-12 (0cb00f8) | `odin build odin/src -o:size -define:BUILD=size` | 3.853 | 0.716 |  |
| Odin -o:minimal (default) | Odin dev-2026-12 (0cb00f8) | `odin build odin/src -o:minimal -define:BUILD=minimal` | 31.905 | 6.351 |  |
| Swift -Ounchecked (unchecked) | Swift 6.4.2 | `swift build -c release -Xswiftc -Ounchecked` | 3.435 | 0.651 |  |
| Swift -O (ranked) | Swift 6.4.2 | `swift build -c release` | 3.587 | 0.682 |  |
| Swift PGO (compiler assertion skipped) | Swift 6.4.2 | `-profile-generate, train, -profile-use=… -Xllvm -assert-continue` | 3.620 | 0.692 | without -assert-continue the compiler crashes |
| Swift -Osize | Swift 6.4.2 | `swift build -c release -Xswiftc -Osize` | 3.941 | 0.737 |  |
| Zig ReleaseFast (unchecked) | Zig 0.17.1 | `zig build -Dcpu=apple_m1 -Doptimize=fast` | 3.615 | 0.668 | build label lines changed in main.zig |
| Zig ReleaseSafe (ranked) | Zig 0.17.1 | `zig build -Dcpu=apple_m1 -Doptimize=safe` | 3.646 | 0.678 |  |
| Zig ReleaseSmall (unchecked) | Zig 0.17.1 | `zig build -Dcpu=apple_m1 -Doptimize=small` | 3.774 | 0.695 | build label lines changed in main.zig |
| Nim -d:danger -O3 (unchecked) | Nim 2.4.4 | `nim c -d:danger --clang.options.speed:-O3` | 3.418 | 0.639 |  |
| Nim -d:release -O3 (ranked) | Nim 2.4.4 | `nim c -d:release --clang.options.speed:-O3` | 4.432 | 0.819 |  |
| Nim -O3 LTO | Nim 2.4.4 | `nim c -d:release --clang.options.speed:-O3 -d:lto` | 4.463 | 0.831 |  |
| Nim -O3 PGO | Nim 2.4.4 | `nim c -d:release … -fprofile-generate, train, -fprofile-use` | 4.472 | 0.824 |  |
| V -prod -no-bounds-checking (unchecked) | V 0.5.3 d80b58e | `v -prod -no-bounds-checking` | 4.046 | 0.763 |  |
| V -prod (later master) | V 0.5.3 d80b58e | `v -prod` | 4.653 | 0.878 |  |
| V -prod (ranked commit e4c91e9) | V 0.5.3 e4c91e9 | `v -prod` | 4.690 | 0.876 |  |
| V -prod PGO | V 0.5.3 d80b58e | `v -prod -cflags "-fprofile-instr-generate", train, -fprofile-instr-use` | 5.032 | 0.957 |  |
| Grace tuned source, SIMD | Grace 0.5.6 | `grace build --release (in grace-tuned/)` | 1.483 | 0.313 | explicit f64x4; the C reference has no explicit SIMD |
| Grace --release (ranked) | Grace 0.5.6 | `grace build --release` | 10.511 | 1.767 |  |
