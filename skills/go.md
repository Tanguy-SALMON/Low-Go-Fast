---
name: go-performance
description: Read before writing or optimising Go code (build flags, floating point, goroutines, plugins).
---
# Go in one page
## Build (measured with Go 1.23.6, arm64 macOS)
- Production: `go build -o app ./cmd/app`. Optimised by default, bounds checks kept. There is no `-O` flag or release mode.
- Debug: `go build -gcflags='all=-N -l' ./cmd/app` (optimisation and inlining off; 2.4x slower here: 19.05 s vs 7.93 s, M1).
- `-gcflags=all=-B` removes bounds checks: under 1% here. Do not use it.
- PGO: a CPU profile saved as `default.pgo` in the main package directory is used by plain `go build` (Go 1.21+). Docs: 2-14%; under 1% here.

## Mistakes an LLM makes
- No `while`, no ternary, no `map`/`filter` methods on slices.
- Unused imports and unused local variables are compile errors.
- Go 1.22+: `for i := range n` works and loop variables are per iteration; drop `v := v` copies when go.mod is 1.22+.
- `max`/`min` are built in (used here with go 1.23).
- Test expected values: the one failure of the agent here was a wrong hand-computed value. Compute it, do not guess.
- `a && b` in the shell hides the second test suite when the first fails; run `go test ./...` once.

## Speed
- Allocate scratch slices once per worker and reuse them (`dst` parameter), not per call.
- Find heap escapes with `go build -gcflags=-m=3 ./pkg`; with Go 1.23 a slice of non-constant size is heap-allocated.
- Profile before tuning: `runtime/pprof`, then `go tool pprof`. High `runtime.mallocgc` means allocation is the problem.
- GC: `GOGC` (CPU against memory), `GOMEMLIMIT` (soft limit, 1.19+).
- Newer toolchain (1.26) and PGO gave no real gain on a float-loop workload here.

## Traps
- arm64 fuses `x*y + z` into one FMA, even across statements. For bit-exact results write `float64(x*y) + z`. Keep those conversions.
- `recover` only covers its own goroutine: a panic in another goroutine kills the process.
- Parallel work: `sync.WaitGroup` plus `atomic.Int64` as next-index; each worker writes only its own result slot.
- `plugin`: Linux, FreeBSD, macOS only; host and plugin need the same toolchain version, flags (`-trimpath` too) and shared dependencies.
- Plugins are never unloaded (about 350 KB per new build here); opening the same path again returns the old one, so copy to a new name.
- Go 1.23.6 plugins on macOS 27 need `-ldflags=-w`, or dlopen refuses them.
- A write to an unmapped non-zero address is a fatal fault, not a recoverable panic.

## Check before saying done
```bash
gofmt -l .      # must print nothing
go vet ./...
go test ./...
go test -race ./...   # if goroutines share data
```

## Sources
- go/README.md, go/internal/, plugins/go/{meta,result}.json, REPORT.md, RESULTS.md, RESULTS-DETAILS.md
- https://go.dev/doc/pgo , https://go.dev/doc/gc-guide , https://go.dev/doc/go1.22 , https://go.dev/ref/spec#Floating_point_operators , https://pkg.go.dev/plugin
