# C built with FTLC (measured on 1 January 2027)

[FTLC](https://github.com/rysana-os/ftlc) is a new C and C++ compiler by Rysana. Version 0.6.1, official `ftlc-a64-macos` binary, SHA-256 checked.
Its macOS version calls itself experimental.

**The C reference of the site is built with Apple clang 21.0.0, `-O3 -ffp-contract=off`.** The same sources, unchanged, with the same flags:

| Apple M1, step 16, median | Apple clang 21.0.0 | FTLC 0.6.1 |
|---|---|---|
| Compute, 1 thread (5 runs) | 3.51 s | 3.78 s |
| Compute, 8 threads (5 runs) | 0.67 s | 0.71 s |
| Clean build on the M1 (3 builds, no cache) | 0.32 s | 0.03 s |
| Peak memory, 1 thread | 26 MB | 27 MB |
| Binary | 53 KB | 151 KB |

All outputs are identical. FTLC builds this program about 10 times as fast and its code takes 7.6% more time.
[Daniel Lemire's test](https://x.com/lemire/status/2136901692126118051) on larger C and C++ libraries, against GCC on x86-64, found builds about 40 times as fast and code 8% slower.

The site shows "C · FTLC", not ranked. The published C figure (3.62 s) is from an earlier session, so compare inside the table above (the site's row: 3.78 s).

Not checked: C++, GCC, the C unit tests built with FTLC. Script: [run.sh](run.sh), raw figures: [results.txt](results.txt).
