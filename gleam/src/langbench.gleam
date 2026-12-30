//// LangBench strategy backtest (SPEC.md), Gleam on the Erlang target.
////
//// Usage: langbench <data_dir> <out_file> <threads> [step]

import gleam/dynamic.{type Dynamic}
import gleam/int
import gleam/io
import gleam/list
import gleam/string
import gleam/string_tree.{type StringTree}
import langbench/array.{type Array}
import langbench/candles.{type Series}
import langbench/fnv
import langbench/format
import langbench/grid.{type Setting}
import langbench/simulate.{type UnitResult}

const usage = "usage: langbench <data_dir> <out_file> <threads> [step]"

const header =
  "sid,symbol,fast,slow,slope_len,slope_min_c,brk,rsi_n,rsi_hi,kstop_t,ktgt_t,hold,trades,wins,net_bps,net_bits,hash\n"

/// Directory of the modules compiled by `gleam build` / `gleam run`.
const dev_build_dir = "/build/dev/erlang/"

/// Validated command line.
pub type Args {
  Args(data_dir: String, out_file: String, threads: Int, step: Int)
}

/// A unit to run: setting and symbol index.
type Unit {
  Unit(setting: Setting, symbol: Int)
}

type Charlist

/// Erlang atoms passed to OTP functions.
type Atom {
  Microsecond
  Langbench
}

type Node

type RequestId(a)

@external(erlang, "init", "get_plain_arguments")
fn plain_arguments() -> List(Charlist)

@external(erlang, "unicode", "characters_to_binary")
fn charlist_to_string(c: Charlist) -> String

@external(erlang, "erlang", "halt")
fn halt(code: Int) -> Nil

@external(erlang, "erlang", "monotonic_time")
fn monotonic_time(unit: Atom) -> Int

@external(erlang, "file", "write_file")
fn write_file(path: String, data: StringTree) -> Dynamic

@external(erlang, "erlang", "node")
fn node() -> Node

@external(erlang, "erpc", "send_request")
fn send_request(node: Node, work: fn() -> a) -> RequestId(a)

@external(erlang, "erpc", "receive_response")
fn receive_response(request: RequestId(a)) -> a

@external(erlang, "persistent_term", "put")
fn persistent_put(key: String, value: Array(Series)) -> Dynamic

@external(erlang, "persistent_term", "get")
fn persistent_get(key: String) -> Array(Series)

@external(erlang, "code", "which")
fn code_which(module: Atom) -> Charlist

pub fn main() -> Nil {
  case parse_args(list.map(plain_arguments(), charlist_to_string)) {
    Error(Nil) -> {
      io.println_error(usage)
      halt(2)
    }
    Ok(args) ->
      case run(args) {
        Ok(Nil) -> Nil
        Error(message) -> {
          io.println_error("error: " <> message)
          halt(1)
        }
      }
  }
}

/// Validates `<data_dir> <out_file> <threads> [step]`.
pub fn parse_args(argv: List(String)) -> Result(Args, Nil) {
  case argv {
    [data_dir, out_file, threads] -> make_args(data_dir, out_file, threads, "1")
    [data_dir, out_file, threads, step] ->
      make_args(data_dir, out_file, threads, step)
    _ -> Error(Nil)
  }
}

fn make_args(
  data_dir: String,
  out_file: String,
  threads: String,
  step: String,
) -> Result(Args, Nil) {
  case int.parse(threads), int.parse(step) {
    Ok(t), Ok(s) if t >= 1 && s >= 1 -> Ok(Args(data_dir, out_file, t, s))
    _, _ -> Error(Nil)
  }
}

fn run(args: Args) -> Result(Nil, String) {
  let t0 = monotonic_time(Microsecond)
  case candles.load_dir(args.data_dir) {
    Error(e) -> Error(e)
    Ok(series) -> {
      let t1 = monotonic_time(Microsecond)
      let symbols = array.from_list(series)
      let nsym = array.size(symbols)
      let units =
        grid.settings(args.step)
        |> list.flat_map(fn(s) {
          int.range(from: nsym - 1, to: -1, with: [], run: fn(acc, k) {
            [Unit(s, k), ..acc]
          })
        })
      let t2 = monotonic_time(Microsecond)
      let results = compute(symbols, units, args.threads)
      let t3 = monotonic_time(Microsecond)
      let names = list.map(series, fn(s) { s.symbol }) |> array.from_list
      case write_results(args.out_file, results_file(units, results, names)) {
        Error(e) ->
          Error("cannot write " <> args.out_file <> ": " <> string.inspect(e))
        Ok(Nil) -> {
          let t4 = monotonic_time(Microsecond)
          let bars = list.fold(series, 0, fn(acc, s) { acc + s.bars })
          print_summary(args, nsym, bars, list.length(units), results)
          io.println(
            "load_s="
            <> seconds(t1 - t0)
            <> " compute_s="
            <> seconds(t3 - t2)
            <> " write_s="
            <> seconds(t4 - t3),
          )
          Ok(Nil)
        }
      }
    }
  }
}

/// Runs every unit, in unit order on this process when `threads` is 1, else on
/// `threads` worker processes each given a contiguous slice of the units.
fn compute(
  symbols: Array(Series),
  units: List(Unit),
  threads: Int,
) -> List(UnitResult) {
  case threads {
    1 -> run_units(symbols, units)
    _ -> {
      // Workers read the candles from a persistent term instead of copying them.
      let key = "langbench_candles"
      let _ = persistent_put(key, symbols)
      let chunk = { list.length(units) + threads - 1 } / threads
      units
      |> list.sized_chunk(int.max(chunk, 1))
      |> list.map(fn(slice) {
        send_request(node(), fn() { run_units(persistent_get(key), slice) })
      })
      |> list.flat_map(receive_response)
    }
  }
}

fn run_units(symbols: Array(Series), units: List(Unit)) -> List(UnitResult) {
  list.map(units, fn(u) {
    simulate.run(array.get(symbols, u.symbol), u.setting)
  })
}

/// The results file: header then one line per unit, in unit order.
fn results_file(
  units: List(Unit),
  results: List(UnitResult),
  names: Array(String),
) -> StringTree {
  list.map2(units, results, fn(u, r) { result_line(u, r, names) })
  |> string_tree.from_strings
  |> string_tree.prepend(header)
}

fn result_line(u: Unit, r: UnitResult, names: Array(String)) -> String {
  let s = u.setting
  [
    int.to_string(s.sid),
    array.get(names, u.symbol),
    int.to_string(s.fast),
    int.to_string(s.slow),
    int.to_string(s.slope_len),
    int.to_string(s.slope_min_c),
    int.to_string(s.brk),
    int.to_string(s.rsi_n),
    int.to_string(s.rsi_hi),
    int.to_string(s.kstop_t),
    int.to_string(s.ktgt_t),
    int.to_string(s.hold),
    int.to_string(r.trades),
    int.to_string(r.wins),
    format.fixed6(r.net),
    format.hex16(format.float_bits(r.net)),
    format.hex16(r.hash),
  ]
  |> string.join(",")
  |> string.append("\n")
}

/// Stdout lines 1 to 3.
fn print_summary(
  args: Args,
  nsym: Int,
  bars: Int,
  units: Int,
  results: List(UnitResult),
) -> Nil {
  let trades = list.fold(results, 0, fn(acc, r) { acc + r.trades })
  let wins = list.fold(results, 0, fn(acc, r) { acc + r.wins })
  let net = list.fold(results, 0.0, fn(acc, r) { acc +. r.net })
  let hash = list.fold(results, fnv.offset, fn(h, r) { fnv.u64_le(h, r.hash) })
  io.println(
    "lang=gleam build="
    <> build_label()
    <> " threads="
    <> int.to_string(args.threads),
  )
  io.println(
    "symbols="
    <> int.to_string(nsym)
    <> " bars="
    <> int.to_string(bars)
    <> " settings="
    <> int.to_string(grid.size)
    <> " units="
    <> int.to_string(units),
  )
  io.println(
    "trades="
    <> int.to_string(trades)
    <> " wins="
    <> int.to_string(wins)
    <> " net_bps="
    <> format.fixed6(net)
    <> " net_bits="
    <> format.hex16(format.float_bits(net))
    <> " hash="
    <> format.hex16(hash),
  )
}

/// Microseconds as seconds with 3 decimals.
fn seconds(us: Int) -> String {
  let ms = us / 1000
  int.to_string(ms / 1000)
  <> "."
  <> string.pad_start(int.to_string(ms % 1000), 3, "0")
}

/// `none` when running from `gleam build` output, `light` from the
/// erlang-shipment export (the two builds load modules from different places).
fn build_label() -> String {
  case
    string.contains(charlist_to_string(code_which(Langbench)), dev_build_dir)
  {
    True -> "none"
    False -> "light"
  }
}

/// Writes the file; `file:write_file/2` returns the atom `ok` or `{error, Reason}`.
fn write_results(path: String, data: StringTree) -> Result(Nil, Dynamic) {
  let outcome = write_file(path, data)
  case dynamic.classify(outcome) {
    "Atom" -> Ok(Nil)
    _ -> Error(outcome)
  }
}
