//! Command line: `<bin> <data_dir> <out_file> <threads> [step]`.

use std.fs
use std.str
use std.sys
use std.time
use candles
use candles.{Candles}
use grid
use report
use runner

const USAGE: str = "usage: backtest <data_dir> <out_file> <threads >= 1> [step >= 1]"

/// What to run, from the command line.
struct Options {
    data_dir: str,
    out_file: str,
    threads: i64,
    step: i64,
}

/// Parses a decimal integer of 1 to 9 digits that is at least 1.
fn parse_count(text: str) -> i64 throws str {
    check text.len() >= 1 && text.len() <= 9 else throw USAGE
    for i in 0..text.len() {
        let byte = str.byte_at(text, i)
        check byte >= 48 && byte <= 57 else throw USAGE
    }
    let value = str.parse_i64_or(text, 0)
    check value >= 1 else throw USAGE
    value
}

/// Parses the arguments, program name excluded.
fn parse_options(args: StrVec) -> Options throws str {
    check args.len() == 3 || args.len() == 4 else throw USAGE
    Options {
        data_dir: args[0],
        out_file: args[1],
        threads: parse_count(args[2])?,
        step: if args.len() == 4 { parse_count(args[3])? } else { 1 },
    }
}

/// Formats the nanoseconds between two instants as seconds with 3 decimals.
fn seconds(from: i64, to: i64) -> str {
    let ms = (to - from + 500000) / 1000000
    "${ms / 1000}.${str.pad_left(str.from_i64(ms % 1000), 3, "0")}"
}

fn count_bars(symbols: Vec[Candles]) -> i64 {
    var bars: i64 = 0
    for c in symbols { bars += c.len() }
    bars
}

/// Loads the candles, runs the grid, writes the results file and the summary.
fn backtest(o: Options, build: str) throws str with fs.Read + fs.Write {
    let all = grid.all_settings()
    let grid_size = all.len()
    let settings = grid.every(all, o.step)

    let t0 = time.now_ns()
    let symbols = candles.load_dir(o.data_dir)?
    let t1 = time.now_ns()
    let results = runner.run_all(symbols, settings, o.threads)?
    let t2 = time.now_ns()
    let text = report.results_text(symbols, settings, results)
    check fs.write_text(o.out_file, text) else throw "${o.out_file}: cannot write"
    let t3 = time.now_ns()

    println("lang=grace build=$build threads=${o.threads}")
    println("symbols=${symbols.len()} bars=${count_bars(symbols)} settings=$grid_size units=${results.len()}")
    println(report.totals_line(results))
    println("load_s=${seconds(t0, t1)} compute_s=${seconds(t1, t2)} write_s=${seconds(t2, t3)}")
}

/// Runs the program; `build` is the label printed on the first line.
/// Returns the exit code: 2 for a bad command line, 1 for any other error.
pub fn run(build: str) -> i64 with fs.Read + fs.Write {
    var args = StrVec.new()
    for i in 1..sys.argc() { args.push(sys.arg(i)) }
    let options = parse_options(args) catch e => {
        eprintln(e)
        return 2
    }
    backtest(options, build) catch e => {
        eprintln("error: $e")
        return 1
    }
    0
}

test "counts are strict positive integers" {
    assert (parse_count("8") catch _ => -1) == 8
    for text in ["", "0", "-1", "+1", "1.5", "x", " 1", "9999999999"] {
        assert (parse_count(text) catch _ => -1) == -1
    }
}

test "the step is optional" {
    let o = parse_options(["d", "o", "2"]) catch _ => { assert false; return }
    assert o.threads == 2 && o.step == 1
    let few = parse_options(["d", "o"]) catch e => { assert e == USAGE; return }
    assert few.threads < 0
}

test "seconds are rounded to the millisecond" {
    assert seconds(0, 1234567890) == "1.235"
    assert seconds(5, 5) == "0.000"
}
