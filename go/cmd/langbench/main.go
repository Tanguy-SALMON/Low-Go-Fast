// Command langbench runs the LangBench strategy backtest described in SPEC.md.
package main

import (
	"errors"
	"fmt"
	"io"
	"os"
	"runtime"
	"strconv"
	"time"

	"langbench/internal/backtest"
	"langbench/internal/market"
	"langbench/internal/report"
)

// buildLabel names the build on standard output. The unoptimised build sets it to
// "none" with the linker flag -X main.buildLabel=none.
var buildLabel = "light"

const usage = `usage: langbench <data_dir> <out_file> <threads> [step]
  threads  integer >= 1
  step     integer >= 1 (default 1): run only the settings with sid % step == 0`

// errUsage reports invalid command-line arguments.
var errUsage = errors.New("invalid arguments")

// config is the parsed command line.
type config struct {
	dataDir string
	outFile string
	threads int
	step    int
}

func main() {
	cfg, err := parseArgs(os.Args[1:])
	if err != nil {
		fmt.Fprintf(os.Stderr, "langbench: %v\n%s\n", err, usage)
		os.Exit(2)
	}
	if err := run(cfg, os.Stdout); err != nil {
		fmt.Fprintf(os.Stderr, "langbench: %v\n", err)
		os.Exit(1)
	}
}

// parseArgs validates the arguments that follow the program name.
func parseArgs(args []string) (config, error) {
	if len(args) != 3 && len(args) != 4 {
		return config{}, fmt.Errorf("%w: want 3 or 4, got %d", errUsage, len(args))
	}
	cfg := config{dataDir: args[0], outFile: args[1], step: 1}
	var err error
	if cfg.threads, err = parsePositive("threads", args[2]); err != nil {
		return config{}, err
	}
	if len(args) == 4 {
		if cfg.step, err = parsePositive("step", args[3]); err != nil {
			return config{}, err
		}
	}
	return cfg, nil
}

// parsePositive parses an integer >= 1.
func parsePositive(name, value string) (int, error) {
	n, err := strconv.Atoi(value)
	if err != nil || n < 1 {
		return 0, fmt.Errorf("%w: %s must be an integer >= 1, got %q", errUsage, name, value)
	}
	return n, nil
}

// run loads the candles, runs the grid, writes the results file and prints the
// summary to stdout.
func run(cfg config, stdout io.Writer) error {
	// One OS thread per worker, whatever the machine or the GOMAXPROCS variable say.
	runtime.GOMAXPROCS(cfg.threads)
	settings := backtest.Grid(cfg.step)

	start := time.Now()
	series, err := market.LoadDir(cfg.dataDir)
	if err != nil {
		return err
	}
	loadTime := time.Since(start)

	start = time.Now()
	results := backtest.Run(series, settings, cfg.threads)
	computeTime := time.Since(start)

	start = time.Now()
	if err := report.WriteFile(cfg.outFile, series, settings, results); err != nil {
		return err
	}
	writeTime := time.Since(start)

	bars := 0
	for _, s := range series {
		bars += s.Len()
	}
	_, err = fmt.Fprintf(stdout,
		"lang=go build=%s threads=%d\nsymbols=%d bars=%d settings=%d units=%d\n%s\nload_s=%.3f compute_s=%.3f write_s=%.3f\n",
		buildLabel, cfg.threads,
		len(series), bars, backtest.GridSize, len(results),
		report.TotalLine(backtest.Total(results)),
		loadTime.Seconds(), computeTime.Seconds(), writeTime.Seconds())
	return err
}
