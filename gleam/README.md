# langbench (Gleam, Erlang target)

The LangBench strategy backtest of `../SPEC.md`, written from scratch in Gleam
with only `gleam_stdlib` and Erlang/OTP modules (called through `@external`).

Toolchain: Gleam 1.19.2, Erlang/OTP 29 (JIT).

```sh
export PATH=~/.local/otp-29.2.1/bin:$PATH
GLEAM=~/.local/gleam-1.19.2/gleam
```

## Build, test, format

```sh
$GLEAM format --check src test
$GLEAM build                     # build "none"
$GLEAM test                      # unit tests (parsing, indicators, formatting)
$GLEAM export erlang-shipment    # build "light": build/erlang-shipment/
```

Gleam has no optimisation levels or float flags: both builds produce the same
BEAM bytecode, run by the same Erlang VM. "none" is `gleam build` run through
`gleam run`; "light" is the documented deployment build (erlang-shipment).
BEAM floats are IEEE-754 binary64 and every arithmetic operation is rounded on
its own (no fused multiply-add, no fast-math).

## Run

```sh
# none
$GLEAM run -- <data_dir> <out_file> <threads> [step]
# light
build/erlang-shipment/entrypoint.sh run <data_dir> <out_file> <threads> [step]
```

Example: `$GLEAM run -- ../data ../out/gleam-none-t10-step16.txt 10 16` then
`cmp ../out/gleam-none-t10-step16.txt ../expected/step16.txt`.

With `threads > 1` the units are split into `threads` contiguous slices, each
run in its own Erlang process (`erpc:send_request` on the local node); the
candles are shared read-only through `persistent_term`.

## Layout

- `src/langbench.gleam`: CLI, threads, output, timings
- `src/langbench/candles.gleam`: CSV loading, exact decimal parsing
- `src/langbench/indicators.gleam`: EMA, ATR, RSI, slope, breakout channel
- `src/langbench/simulate.gleam`: one unit (indicators + trading loop)
- `src/langbench/grid.gleam`, `fnv.gleam`, `format.gleam`, `array.gleam`
- `test/langbench_test.gleam`: unit tests (no framework: `assert` + `main`)
