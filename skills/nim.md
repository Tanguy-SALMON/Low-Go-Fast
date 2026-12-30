---
name: nim-performance
description: Read before writing, building or optimising Nim code (2.4), including plugins (dynamic libraries).
---
# Nim in one page
## Build (tested: 2.4.4, clang backend)
- Production: `nim c -d:release app.nim` (optimiser on, bounds and overflow checks kept).
- Debug: `nim c app.nim` (no optimiser, all checks, stack traces).
- `-d:danger` turns ALL runtime checks off: do not use it to get speed without saying so.
- Read `nim.cfg`/`*.nims` first: they can override the level (this repo set `clang.options.speed = "-O1"`). Force: `--clang.options.speed:-O3`.
- Memory manager: ORC by default (`--mm:orc`); `threads:on`.
- Exact floats on arm64: `--passC:-ffp-contract=off`, else clang fuses `a*b + c`.
## Mistakes an LLM makes
- Real error here: an `object` with `Positive` fields declared without values: `The Options type doesn't have a default value. The following fields must be initialized`. Build it in one constructor with every such field: `Options(threads: t, step: s)`.
- Unused imports warn (6 `UnusedImport` here); `styleCheck:error` rejects inconsistent identifier casing.
- `std/re` and `std/nre` are deprecated in 2.4: use `std/nre2` or nim-regex (`std/nre2` needs the `regex` package: it did not compile on a bare 2.4.4 install).
- `tables.getOrDefault` argument `default` was renamed `def`.
- Do not report a build fixed before rebuilding: here an edit silently not applied gave the same error twice.
## Speed
- Level matters: Apple M1 backtest 6.23 s at `-O1`, 4.42 s with `-d:release` clang `-O3` (separate sessions).
- `-d:lto` enables link-time optimisation. `--panics:on` gives smaller code and more optimiser freedom, but defects then kill the process.
- Allocate with `newSeq[float](n)` once per worker; do not grow or copy seqs in hot loops.
- Pass data as `openArray[T]` (pointer + length, no copy); `sink T` parameters and `lent T` returns cut copies.
- Threads: `createThread(t, work, addr job)` + `joinThreads`; `Atomic[int]` (`std/atomics`) hands out work; one result slot per unit.
- `--passC:-ffast-math` is possible but changes float results.
## Traps
- Unsigned arithmetic wraps and is unchecked, conversions to unsigned too; signed overflow is checked (except `-d:danger`).
- `floatChecks` (NaN/Inf) are off by default.
- Implicit `result` starts as binary zero: a forgotten branch returns 0 silently.
- Never pass `-w` and then claim no C warnings.
- Plugins: build host and library with `-d:useNimRtl` against one `nimrtl`; without it exceptions are lost and the host reads 0 as success.
- Plugins (macOS): link with `-dead_strip` or the library never unloads; a `{.threadvar.}` keeps it loaded anyway: load each version under a new name.
- Plugins: call `NimDestroyGlobals` before unload (globals are not destroyed); foreign threads need `setupForeignThreadGc` / `tearDownForeignThreadGc`.
- `symAddr` is untyped: nothing checks the signature. `std/segfaults` did not catch a null write on macOS.
## Check before saying done
```sh
nim c -r tests/tall.nim          # or the project's test entry
nim c -d:release -r tests/tall.nim
nimpretty --indent:2 --maxLineLen:80 src/*.nim
```
- Run the release binary on real data and compare output.
## Sources
- nim/README.md, nim/nim.cfg, nim/src/, REPORT.md, RESULTS.md, RESULTS-DETAILS.md, plugins/nim/meta.json, make.sh
- https://nim-lang.org/docs/nimc.html , https://nim-lang.org/docs/manual.html , https://nim-lang.org/docs/destructors.html
- https://nim-lang.org/docs/typedthreads.html , https://nim-lang.org/docs/dynlib.html ; 2.4.0 changelog
