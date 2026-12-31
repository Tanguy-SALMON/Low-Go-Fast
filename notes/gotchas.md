# Machine and tooling pitfalls

## macOS

- `dlclose` never unloads a library with thread-local variables; Swift libraries stay for another reason (`__objc_imageinfo`). A replaced plugin loaded from the same path may silently run old code. See [plugins.md](plugins.md).
- The first load of a new file is checked by the system (about 44 to 47 ms on the M5 for a fresh copy). The bench makes one untimed launch per binary first.
- `cp` onto a mapped library can get the process killed (seen with Swift); files should arrive by rename.
- A process started from a desktop app or agent session can inherit its Mach exception port. Faulting children then hang instead of dying (`plugins/run.py` resets it). SBCL spins at its first garbage collection; `--dynamic-space-size 16GB` avoids it ([lisp/README.md](../lisp/README.md)).
- No `<threads.h>`; use pthreads.
- Go 1.23.6 plugins need `-ldflags=-w` on macOS 27.
- Zig without `-Dcpu=apple_m1` builds for the build Mac's newer processor.
- arm64 compilers may fuse `a*b+c` (clang, Go, OCaml): [skills/](../skills/) gives the fix per language; check with `otool -tv`.
- V `none` and Lisp need `libgc.dylib` and `libzstd.1.dylib` on the bench Mac; `bench.sh` copies them and sets `DYLD_LIBRARY_PATH`.

## Bench procedure

- Build on the M5, time on the M1, one process at a time, with a C control in the same session. Commands: [README.md](../README.md#run-the-benchmark), `bench.sh`, `tools/bench-six.sh` (the six later languages). `bench.sh` does not build Odin.
- `LANGS=... LEVELS=... ./bench.sh build` rewrites the rows file: use it for trials only.
- Every output is compared with `expected/`. Line 1 of standard output is a label, not compared.
- 8 threads on the M1 are 4 fast and 4 slow cores: about 5x speed-up.
- The bench Mac runs other services that must stay up: record load and busy processes before and after, and do not stop them.
- Build times come from a busy Mac and are indicative. "Clean" may or may not include the standard library, depending on the compiler's cache.
- Kujo: a full 1-thread run takes about 57 minutes, above the 15 minute limit of `bench.sh`; its scheduler also stops after 120 s in `await` ([kujo/README.md](../kujo/README.md)).

## Measuring mistakes already made here

- A build failed and the timing run used the previous binary (Blood redo, attempt 17). Check the build before timing.
- An edit or copy script left an empty source folder before a build (same log, attempts 16 and 30 to 32).
- Synthetic test candles that produce no trade: tests in several languages failed or proved nothing. Assert `trades > 0`.
- A benchmark whose input never changes can be computed once by the compiler (Sweat dot product kernel).
- Output cut or filtered by `grep` makes error counts lower bounds.
- Loaded-machine results can invent effects: a 13 to 14% incremental slowdown on the M5 did not show on the idle M1.

## Causes checked on 31 December 2026
- Lisp plugin test `memory_freed` fails about 1 run in 8: GC noise passes the 512 KB floor in `plugins/run.py` by a few bytes; no plugin file stays mapped, so no leak. Threshold left as is.
- macOS checks every newly copied dylib at first load (about 40 to 60 ms on an M5, any language); the same file or a hard link loads in under 1 ms (Go about 4 ms).

## C with TCC (30 December 2026)
- V's bundled TCC 0.9.28rc (arm64 macOS) does not build the C version: `src/report.c` uses a 128-bit integer type, which TCC lacks. The source was not changed, so there is no TCC figure.
- TCC also needs its own headers passed by hand: `-B<tcc>/lib -I<tcc>/lib/include -I<SDK>/usr/include`.
