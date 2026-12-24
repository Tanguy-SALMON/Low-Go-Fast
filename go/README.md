# LangBench in Go

Go implementation of the backtest specified in [`../SPEC.md`](../SPEC.md). Standard library only, Go 1.23 or later.

## Build

Run from this folder.

```bash
# none: optimisations (-N) and inlining (-l) disabled, in every package including the standard library
go build -gcflags='all=-N -l' -ldflags='-X main.buildLabel=none' -o bin/langbench-none ./cmd/langbench

# light: the default build
go build -o bin/langbench-light ./cmd/langbench
```

## Test

```bash
gofmt -l .        # prints nothing when every file is formatted
go vet ./...
go test ./...
```

## Run

```bash
# <bin> <data_dir> <out_file> <threads> [step]
bin/langbench-light ../data ../out/go-light-step16.txt 10 16
cmp ../out/go-light-step16.txt ../expected/step16.txt
```

Exit codes: 0 success, 1 invalid data or I/O error, 2 invalid arguments.

## Layout

| Path | Content |
|---|---|
| `cmd/langbench` | command line, timings, summary |
| `internal/market` | candle files and exact decimal parsing |
| `internal/indicator` | EMA, ATR, RSI, regression slope, breakout channel |
| `internal/backtest` | settings grid, simulation, trade hash, workers |
| `internal/report` | results file and number formatting |

## Notes

- **No fused multiply-add.** On arm64 the Go compiler turns `x*y + z` into one fused instruction, even across statements.
  The [language specification](https://go.dev/ref/spec#Floating_point_operators) guarantees that an explicit conversion prevents
  it, hence `float64(x*y)` wherever a product feeds a sum. Do not "simplify" those conversions away.
- **Threads.** `GOMAXPROCS` is set to `threads`: N workers (goroutines) on N processors. With `threads = 1` the units run on the main goroutine.
- **No caching.** Each unit recomputes every indicator; only the memory of the scratch arrays is reused.
