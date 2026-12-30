///|
const USAGE : String = "usage: backtest <data_dir> <out_file> <threads> [step]"

///|
const HEADER : String = "sid,symbol,fast,slow,slope_len,slope_min_c,brk,rsi_n,rsi_hi,kstop_t,ktgt_t,hold,trades,wins,net_bps,net_bits,hash\n"

///|
/// Command-line arguments (SPEC section 1).
priv struct Cli {
  data_dir : String
  out_file : String
  threads : Int32
  step : Int32
}

///|
/// A strictly decimal integer `>= 1`, or `None`.
fn parse_positive(s : String) -> Int32? {
  if s.length() == 0 || s.length() > 9 {
    return None
  }
  let mut v = 0
  for ch in s {
    if ch < '0' || ch > '9' {
      return None
    }
    v = v * 10 + (ch.to_int() - '0'.to_int())
  }
  if v >= 1 {
    Some(v)
  } else {
    None
  }
}

///|
/// Parse `<data_dir> <out_file> <threads> [step]` (program name excluded).
fn parse_cli(args : ArrayView[String]) -> Cli? {
  match args {
    [data_dir, out_file, threads] => {
      guard parse_positive(threads) is Some(threads) else { return None }
      Some({ data_dir, out_file, threads, step: 1, })
    }
    [data_dir, out_file, threads, step] => {
      guard parse_positive(threads) is Some(threads) else { return None }
      guard parse_positive(step) is Some(step) else { return None }
      Some({ data_dir, out_file, threads, step, })
    }
    _ => None
  }
}

///|
/// Strict byte-order comparison of two ASCII/UTF-8 file names.
fn compare_bytes(a : Bytes, b : Bytes) -> Int32 {
  let n = if a.length() < b.length() { a.length() } else { b.length() }
  for i in 0..<n {
    if a[i] != b[i] {
      return a[i].to_int() - b[i].to_int()
    }
  }
  a.length() - b.length()
}

///|
/// Load every regular `*.csv` file of `dir`, sorted by name in byte order.
/// Returns the symbols and their candles.
async fn load(dir : String) -> (Array[String], Array[@lib.Candles]) {
  let names = @fs.readdir(dir).filter(n => n.has_suffix(".csv"))
  names.sort_by((a, b) => compare_bytes(@utf8.encode(a), @utf8.encode(b)))
  let symbols = []
  let candles = []
  for name in names {
    let path = "\{dir}/\{name}"
    guard @fs.kind(path) is Regular else { continue }
    let data = @fs.read_binary(path)
    let c = @lib.parse_candles(data) catch {
      @lib.ParseError(line~, msg~) => fail("\{path}:\{line}: \{msg}")
    }
    symbols.push(name[:name.length() - 4].to_owned())
    candles.push(c)
  }
  if symbols.is_empty() {
    fail("no .csv file in \{dir}")
  }
  (symbols, candles)
}

///|
/// Append one results line for unit `u`.
fn write_line(
  sb : StringBuilder,
  s : @lib.Setting,
  symbol : String,
  r : @lib.UnitResult,
) -> Unit {
  sb.write_string(s.sid.to_string())
  sb.write_char(',')
  sb.write_string(symbol)
  for
    v in [
      s.fast,
      s.slow,
      s.slope_len,
      s.slope_min_c,
      s.brk,
      s.rsi_n,
      s.rsi_hi,
      s.kstop_t,
      s.ktgt_t,
      s.hold,
      r.trades,
      r.wins,
    ] {
    sb.write_char(',')
    sb.write_string(v.to_string())
  }
  sb.write_string(
    ",\{@lib.format_fixed6(r.net)},\{@lib.hex16(r.net.reinterpret_as_uint64())},\{@lib.hex16(r.hash)}\n",
  )
}

///|
/// Seconds since `t0`, with 3 decimals.
fn seconds(t0 : @bench.Timestamp) -> String {
  let ms = (@bench.monotonic_clock_end(t0) / 1000.0).to_int64()
  let frac = (ms % 1000L).to_string()
  "\{ms / 1000L}.\{"0".repeat(3 - frac.length())}\{frac}"
}

///|
/// Entry point: load, run every selected unit, write the results.
/// `build` is the build label of SPEC 8.2 (`none` or `light`).
pub async fn run(build : String) -> Unit {
  let argv = @env.args()
  guard parse_cli(argv[1:]) is Some(cli) else {
    @stdio.stderr.write(@utf8.encode("\{USAGE}\n"))
    @env.exit(2)
  }
  let t_load = @bench.monotonic_clock_start()
  let (symbols, candles) = load(cli.data_dir) catch {
    e => {
      @stdio.stderr.write(@utf8.encode("error: \{e}\n"))
      @env.exit(1)
    }
  }
  let load_s = seconds(t_load)
  let grid = @lib.build_grid()
  let nsym = symbols.length()
  let units = []
  let mut bars = 0
  let mut max_bars = 0
  for c in candles {
    bars += c.length()
    if c.length() > max_bars {
      max_bars = c.length()
    }
  }
  for s in grid {
    if s.sid % cli.step == 0 {
      for k in 0..<nsym {
        units.push(s.sid * nsym + k)
      }
    }
  }
  let t_compute = @bench.monotonic_clock_start()
  let results = run_units(candles, grid, units, max_bars, cli.threads)
  let compute_s = seconds(t_compute)
  let t_write = @bench.monotonic_clock_start()
  let sb = StringBuilder()
  sb.write_string(HEADER)
  let mut trades = 0
  let mut wins = 0
  let mut net = 0.0
  let mut hash = @lib.FNV_OFFSET
  for i, u in units {
    let r = results[i]
    write_line(sb, grid[u / nsym], symbols[u % nsym], r)
    trades += r.trades
    wins += r.wins
    net = net + r.net
    hash = @lib.fnv_u64(hash, r.hash)
  }
  @fs.write_text(cli.out_file, sb.to_string())
  let write_s = seconds(t_write)
  println("lang=moonbit build=\{build} threads=\{cli.threads}")
  println(
    "symbols=\{nsym} bars=\{bars} settings=\{grid.length()} units=\{units.length()}",
  )
  println(
    "trades=\{trades} wins=\{wins} net_bps=\{@lib.format_fixed6(net)} net_bits=\{@lib.hex16(net.reinterpret_as_uint64())} hash=\{@lib.hex16(hash)}",
  )
  println("load_s=\{load_s} compute_s=\{compute_s} write_s=\{write_s}")
}
