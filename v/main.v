// LangBench strategy backtest, command line entry point.
//
// Usage: langbench <data_dir> <out_file> <threads> [step]
module main

import backtest
import os
import strconv
import time

// build_label is printed on stdout; the light build passes `-d build_label=light`.
const build_label = $d('build_label', 'none')

const usage = 'usage: langbench <data_dir> <out_file> <threads> [step]
  data_dir  folder with the <SYMBOL>.csv candle files
  out_file  results file to write (overwritten)
  threads   integer >= 1
  step      optional integer >= 1 (default 1): run only the settings with sid % step == 0'

// Options holds the validated command line.
struct Options {
	data_dir string
	out_file string
	threads  int
	step     int
}

fn main() {
	options := parse_options(os.args[1..]) or {
		eprintln('error: ${err}\n${usage}')
		exit(2)
	}
	run(options) or {
		eprintln('error: ${err}')
		exit(1)
	}
}

// parse_options validates the command line arguments (program name excluded).
fn parse_options(args []string) !Options {
	if args.len !in [3, 4] {
		return error('expected 3 or 4 arguments, got ${args.len}')
	}
	return Options{
		data_dir: args[0]
		out_file: args[1]
		threads:  parse_positive('threads', args[2])!
		step:     if args.len == 4 { parse_positive('step', args[3])! } else { 1 }
	}
}

// parse_positive parses `text` as an integer >= 1; `name` is used in the error.
fn parse_positive(name string, text string) !int {
	value := strconv.atoi(text) or { return error('${name} is not an integer: "${text}"') }
	if value < 1 {
		return error('${name} must be >= 1, got ${value}')
	}
	return value
}

// run loads the candles, computes every unit, writes the results file and prints the summary.
fn run(options Options) ! {
	settings := backtest.build_grid()

	load_watch := time.new_stopwatch()
	series := backtest.load_dir(options.data_dir)!
	load_s := load_watch.elapsed().seconds()

	units := backtest.select_units(settings.len, series.len, options.step)
	compute_watch := time.new_stopwatch()
	results := backtest.run_units(series, settings, units, options.threads)
	compute_s := compute_watch.elapsed().seconds()

	write_watch := time.new_stopwatch()
	report := backtest.format_results(series, settings, units, results)!
	os.write_file(options.out_file, report)!
	write_s := write_watch.elapsed().seconds()

	mut bars := 0
	for s in series {
		bars += s.len()
	}
	totals := backtest.sum_results(results)
	println('lang=v build=${build_label} threads=${options.threads}')
	println('symbols=${series.len} bars=${bars} settings=${settings.len} units=${units.len}')
	println('trades=${totals.trades} wins=${totals.wins} net_bps=${backtest.format_fixed6(totals.net)!} net_bits=${backtest.f64_hex(totals.net)} hash=${backtest.hex16(totals.hash)}')
	println('load_s=${load_s:.3f} compute_s=${compute_s:.3f} write_s=${write_s:.3f}')
}
