// LangBench strategy backtest, written from ../SPEC.md.
//
// Files: candles.v (section 3), indicators.v (4), simulation.v (5), grid.v (6),
// runner.v (6 and 7), hash.v (8.3), output.v (8).
//
// Floating point rule used everywhere (section 2): one operation per statement, stored in its
// own variable. The C compiler may only fuse a multiply and an add that are written in the
// same expression, so this form keeps every product rounded on its own without any flag.
module main

import os
import strconv
import time

const usage = 'usage: langbench <data_dir> <out_file> <threads> [step]'
const exit_usage = 2

// Config is the parsed command line.
struct Config {
	data_dir string
	out_file string
	threads  int
	step     int = 1
}

// parse_args reads the arguments (program name excluded) and checks their count and ranges.
fn parse_args(args []string) !Config {
	if args.len !in [3, 4] {
		return error('expected 3 or 4 arguments, got ${args.len}')
	}
	return Config{
		data_dir: args[0]
		out_file: args[1]
		threads:  parse_positive('threads', args[2])!
		step:     if args.len == 4 { parse_positive('step', args[3])! } else { 1 }
	}
}

// parse_positive reads an integer that must be 1 or more; `name` is used in the error.
fn parse_positive(name string, text string) !int {
	value := strconv.atoi(text) or { return error('${name} is not an integer: "${text}"') }
	if value < 1 {
		return error('${name} must be 1 or more, got ${value}')
	}
	return value
}

// build_label tells which of the two builds this binary is.
fn build_label() string {
	$if prod {
		return 'prod'
	} $else {
		return 'default'
	}
}

// run loads the candles, computes every run unit, writes the results file and prints the summary.
fn run(config Config) ! {
	settings := build_grid()
	mut clock := time.new_stopwatch()

	symbols := load_symbols(config.data_dir)!
	load_s := clock.elapsed().seconds()

	run_settings := select_settings(settings, config.step)
	clock.restart()
	results := run_units(symbols, run_settings, config.threads)
	compute_s := clock.elapsed().seconds()

	clock.restart()
	write_results(config.out_file, symbols, run_settings, results)!
	write_s := clock.elapsed().seconds()

	mut bars := 0
	for symbol in symbols {
		bars += symbol.closes.len
	}
	println('lang=v build=${build_label()} threads=${config.threads}')
	println('symbols=${symbols.len} bars=${bars} settings=${settings.len} units=${results.len}')
	println(summarize(results).line()!)
	println('load_s=${load_s:.3f} compute_s=${compute_s:.3f} write_s=${write_s:.3f}')
}

fn main() {
	config := parse_args(os.args[1..]) or {
		eprintln('${err.msg()}\n${usage}')
		exit(exit_usage)
	}
	run(config) or {
		eprintln('error: ${err.msg()}')
		exit(1)
	}
}
