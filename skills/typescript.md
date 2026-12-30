---
name: typescript-performance
description: Read before writing or optimising TypeScript run on Node.js (CPU-bound code, worker threads, type stripping).
---
# TypeScript in one page
## Build (tested: tsc 7.1.2, Node.js 26.15.1)
- Production and dev are the same: `npx tsc -p tsconfig.json`, then `node <outDir>/main.js` with no flags.
- tsc has no optimisation levels: it type-checks and emits JavaScript; V8 compiles at run time. Do not invent `-O`.
- Node also runs `.ts`/`.mts` directly by stripping types: no type check happens (a wrongly typed file runs). Keep `tsc --noEmit` in CI.
- No `--target es5` (lowest is `es6`); no WebAssembly target.

## Mistakes an LLM makes
- Direct run: no `enum`, runtime `namespace`, parameter properties, import aliases, decorators, `.tsx`.
- Direct run: imports need the real extension (`./x.ts`) and `import type` for types; `tsconfig.json` (incl. `paths`) is ignored.
- tsc-compiled ESM (`"module": "nodenext"`, `"type": "module"`): relative imports end in `.js` (`./candles.js`).
- Recommended for direct run: `erasableSyntaxOnly`, `verbatimModuleSyntax`, `rewriteRelativeImportExtensions`, `module: nodenext`.
- With `noUncheckedIndexedAccess` (not part of `strict`), typed-array reads need `!` (`a[i]!`); that is a type assertion, not a bounds check.

## Speed
- Numeric data in preallocated `Float64Array`/`Int32Array`, reused per worker (`Scratch` in `typescript/src/backtest.ts`).
- Read object fields into local constants before the hot loop.
- No `BigInt` in hot loops: keep 64-bit hashes as two 32-bit halves with `Math.imul` and `>>> 0` (`src/format.ts`).
- CPU parallelism: `worker_threads` (not `Promise.all`); share input and result slots in `SharedArrayBuffer`, claim work with `Atomics.add`.
- Measured (Apple M1): 10.55 s at 1 thread, 2.06 s at 8; 2.99x the reference in RESULTS.md. These are whole-design figures, not the gain of any one idiom.

## Traps
- `number` is IEEE binary64, each `+ - * /` rounded alone: no FMA. Integers are exact only up to 2^53 (`Number.isSafeInteger`).
- Bit operators truncate to 32 bits; `a * b` of two 32-bit values is not exact: use `Math.imul` or split.
- `toFixed` rounds exact ties up (`(0.125).toFixed(2)` is `"0.13"`): ties-to-even needs your own code.
- Out-of-range typed-array reads give `undefined`, writes are silently ignored.
- Plugins: `import()` cannot unload; about 4 KB heap stays per reload of a tiny module; add `?v=N` to get new code. `.cts` + `require()` + cache delete does free it.
- Plugins: reloading a file does not reload what it imports.
- Plugins: exceptions are catchable; `process.abort()` kills the host from the main thread (in a worker it throws). A bad `node:ffi` address kills the process even in a worker. Isolate with a child process.
- Permission flags are not a security boundary against malicious code.

## Check before saying done
```sh
npx tsc -p tsconfig.json --noEmit
npx tsc -p tsconfig.json && node --test "dist/**/*.test.js"
```
- Run the emitted program and compare output byte for byte.

## Sources
- typescript/README.md, typescript/src, typescript/tsconfig.json, typescript/package.json, plugins/typescript/{meta,result}.json, RESULTS.md
- https://nodejs.org/api/typescript.html , /api/esm.html , /api/permissions.html
