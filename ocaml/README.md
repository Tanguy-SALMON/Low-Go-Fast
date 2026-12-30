# LangBench backtest in OCaml

Implementation of `../SPEC.md` in OCaml 5.5 (native code, `ocamlopt`, no flambda),
standard library only (plus `Domain`/`Atomic` for workers and a 10-line C stub for a
monotonic clock).

Layout: `src/` library (`Candles` parsing, `Indicators`, `Grid`, `Sim`, `Fnv`, `Report`,
`Clock`), `bin/main.ml` CLI, `test/` unit tests.

## Setup

```sh
eval $(~/.local/opam-2.6.1/bin/opam env --switch 5.5.2 --set-switch)
```

## Build

```sh
dune build                    # build "none": dune dev profile
dune build --profile release  # build "light": dune release profile
```

The binary is `_build/default/bin/main.exe`; it prints `build=none` or `build=light`
from the profile it was built with.

## Test and format

```sh
dune test                     # add --profile release for the light build
dune fmt                      # ocamlformat 0.30.0
```

## Run

```sh
_build/default/bin/main.exe ../data ../out/ocaml-light/t10-step16.txt 10 16
cmp ../out/ocaml-light/t10-step16.txt ../expected/step16.txt
```

Usage: `main.exe <data_dir> <out_file> <threads> [step]`; bad arguments exit 2,
bad data exits 1.

## Floating point

The arm64 backend can fuse `a *. b +. c` into `fmadd`. Every product is bound
with its own `let` before it is added, which keeps it separate; check with
`otool -tv _build/default/src/.backtest.objs/native/*.o | grep -ciE 'fmadd|fmsub|fnmadd|fnmsub'`
(must print 0). `net_bps` uses `Printf "%.6f"` (C `printf`, exact binary value,
ties to even), checked against the SPEC 8.4 vectors in the tests.
