# Backtest (Elixir)

Implementation of `../SPEC.md` in Elixir, standard library only (Elixir + Erlang/OTP).

Toolchain: Elixir 1.20.5 on Erlang/OTP 29.2.1 (BEAM JIT).

```sh
export PATH=~/.local/elixir-1.20.5/bin:~/.local/otp-29.2.1/bin:$PATH
```

## Builds

Elixir has no optimisation levels: the compiler always emits the same BEAM code
and the JIT translates it at load time. The two builds differ only in Mix
environment and packaging. No fast-math or fused multiply-add exists on the BEAM:
each float operation is a separate instruction rounded to binary64.

| Label | Build | Run |
|---|---|---|
| `none` | `mix compile` (MIX_ENV=dev, the default) | `mix run -e 'Backtest.CLI.main(System.argv())' -- <data_dir> <out_file> <threads> [step]` |
| `light` | `MIX_ENV=prod mix release` | `_build/prod/rel/backtest/bin/backtest eval 'Backtest.CLI.main(System.argv())' <data_dir> <out_file> <threads> [step]` |

`threads = N > 1` runs the units on at most N concurrent BEAM processes
(`Task.async_stream`, `max_concurrency: N`) spread over the VM's schedulers
(one OS thread per core by default); `threads = 1` runs them on the calling process.

## Test and check

```sh
mix format --check-formatted
mix test
mix run -e 'Backtest.CLI.main(System.argv())' -- ../data ../out/elixir-none-t10-step16.txt 10 16
cmp ../out/elixir-none-t10-step16.txt ../expected/step16.txt
```
