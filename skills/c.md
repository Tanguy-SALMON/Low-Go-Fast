---
name: c-performance
description: Read before writing, building or optimising C (Apple clang, macOS arm64).
---
# C in one page

## Build (tested: Apple clang 21.0.0, arm64)
- Production: `clang -std=c17 -O3 -ffp-contract=off -pthread` plus warnings. A normal build checks no array bounds or overflow at any level.
- Debug: the same with `-O0 -g`.
- Warnings: `-Wall -Wextra -Wpedantic -Wshadow -Wconversion -Wsign-conversion -Wdouble-promotion -Wstrict-prototypes -Wmissing-prototypes`
- Sanitizers (check builds, never timed): `-O1 -g -fsanitize=address,undefined -fno-sanitize-recover=all`; `-fsanitize=thread -g -O1` as a separate build.

## Mistakes an LLM makes
- `#include <threads.h>`: macOS has none. Use `pthread.h`.
- Strict `-std=c17` with POSIX calls: add `-D_POSIX_C_SOURCE=200809L` (portable code; glibc hides them without it).
- Mixing `float` and `double`: `-Wdouble-promotion` (recorded here, in test code).
- `unsigned __int128` is a clang/gcc extension, not C17.
- `-ffast-math` as a speed flag: it sets `-ffp-contract=fast` and changes results.

## Speed
- Use `-O3`: 3.62 s against 3.79 s at `-O1` (1 thread, Apple M1, this backtest; two sessions, same C control).
- One flat array per field (all closes together), not an array of structs, for column scans.
- Allocate scratch buffers once per worker and reuse them; never `malloc` in the unit loop.
- Hand out work with an atomic counter; each worker writes to its unit's own result slot (no lock).
- 8 threads gave about 5x on the M1 (4 fast + 4 slow cores).

## Traps
- Clang fuses `a * b + c` in one expression by default (`-ffp-contract=on`). For reproducible bits: `-ffp-contract=off`.
- Signed overflow, out-of-bounds access and use-after-free are undefined behaviour: run the sanitizers.
- Write float max/min and sum order explicitly when output must match another implementation.
- Plugins: `-dynamiclib`, `dlopen`/`dlsym`/`dlclose`. `dlsym` checks no signature. A crash in a plugin kills the host; isolate untrusted code in a child process.
- `dlclose` unloads only when the last reference is gone.

## Check before saying done
```sh
# in this repo's c/ folder (its make builds -O0 and -O1, not -O3)
make && make test           # both builds, zero warnings
make verify                 # output byte-identical, 1 and 10 threads
```
- Run the tests once under ASan+UBSan, and threaded code under TSan.
- A test on synthetic data must assert that something happened (e.g. trades > 0), or it proves nothing.

## Sources
- `c/README.md`, `c/Makefile`, `RESULTS.md`, `REPORT.md`, `language.html`, `plugins/c/`
- https://clang.llvm.org/docs/UsersManual.html
- https://clang.llvm.org/docs/AddressSanitizer.html
- https://clang.llvm.org/docs/ThreadSanitizer.html
- https://clang.llvm.org/docs/UndefinedBehaviorSanitizer.html
