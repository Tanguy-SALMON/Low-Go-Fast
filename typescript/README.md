# LangBench backtest in TypeScript (Node.js)

Implementation of `../SPEC.md` in TypeScript, compiled with `tsc` 7.1.2 and run on Node.js 26.15.1.
Standard library only (`node:fs`, `node:worker_threads`, `node:test`, ...); dev dependencies are
`typescript` and `@types/node`.

## Layout

- `src/candles.ts` CSV loading and exact decimal parsing (section 3)
- `src/indicators.ts` EMA, ATR, RSI, slope, channel (section 4)
- `src/backtest.ts` grid, simulation, shared work queue (sections 5 to 7)
- `src/format.ts` 6-decimal formatting, f64 bits, FNV-1a 64 (section 8)
- `src/main.ts` CLI; `src/worker.ts` worker thread entry
- `src/*.test.ts` unit tests (`node:test`)

## Build

TypeScript has no optimisation levels: `tsc` only type-checks and emits JavaScript; V8 compiles it at run time.
Both builds use the same command and differ only by output directory, whose name is the build label printed on stdout.

```sh
export PATH=~/.local/node-v26.15.1-darwin-arm64/bin:$PATH
npm install                                  # typescript 7.1.2, @types/node 26
npx tsc -p tsconfig.json --outDir dist/none  # build "none"  (npm run build:none)
npx tsc -p tsconfig.json --outDir dist/light # build "light" (npm run build:light)
```

## Test

```sh
npm test    # node --test "dist/none/**/*.test.js"
```

## Run

```sh
node dist/none/main.js  ../data ../out/typescript-none-t1-step16.txt 1 16
node dist/light/main.js ../data ../out/typescript-light-t10-step1.txt 10
```

Arguments: `<data_dir> <out_file> <threads> [step]`. Usage errors exit with code 2, input errors with code 1.
`threads > 1` uses `worker_threads` sharing the candles and result slots through `SharedArrayBuffer`.

## Floating point

JavaScript numbers are IEEE-754 binary64 and every `+ - * /` is rounded on its own (ECMAScript semantics), so
V8 never fuses or contracts operations; no runtime flags are used.
