//// Loading candle files (SPEC section 3): exact decimal parsing, strict validation.

import gleam/dynamic.{type Dynamic}
import gleam/float
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import gleam/string
import langbench/array.{type Array}

/// The candles of one symbol, one array per price column.
pub type Series {
  Series(
    symbol: String,
    bars: Int,
    open: Array(Float),
    high: Array(Float),
    low: Array(Float),
    close: Array(Float),
  )
}

type Charlist

@external(erlang, "file", "list_dir")
fn list_dir(dir: String) -> Result(List(Charlist), Dynamic)

@external(erlang, "file", "read_file")
fn read_file(path: String) -> Result(BitArray, Dynamic)

@external(erlang, "filelib", "is_regular")
fn is_regular(path: String) -> Bool

@external(erlang, "unicode", "characters_to_binary")
fn charlist_to_string(name: Charlist) -> String

/// Loads every regular `*.csv` file of `dir`, sorted by file name in byte order.
pub fn load_dir(dir: String) -> Result(List(Series), String) {
  use names <- result.try(
    list_dir(dir)
    |> result.map_error(fn(e) {
      "cannot list " <> dir <> ": " <> string.inspect(e)
    }),
  )
  names
  |> list.map(charlist_to_string)
  |> list.filter(fn(name) {
    string.ends_with(name, ".csv") && is_regular(dir <> "/" <> name)
  })
  |> list.sort(string.compare)
  |> list.try_map(fn(name) {
    load_file(dir <> "/" <> name, string.drop_end(name, 4))
  })
}

fn load_file(path: String, symbol: String) -> Result(Series, String) {
  use bytes <- result.try(
    read_file(path)
    |> result.map_error(fn(e) {
      "cannot read " <> path <> ": " <> string.inspect(e)
    }),
  )
  parse_csv(symbol, bytes)
  |> result.map_error(fn(e) { path <> ": " <> e })
}

/// Parses the whole content of one candle file.
pub fn parse_csv(symbol: String, bytes: BitArray) -> Result(Series, String) {
  parse_lines(bytes, 1, None, [], [], [], [])
  |> result.map(fn(cols) {
    let #(o, h, l, c) = cols
    Series(
      symbol:,
      bars: list.length(c),
      open: array.from_list(list.reverse(o)),
      high: array.from_list(list.reverse(h)),
      low: array.from_list(list.reverse(l)),
      close: array.from_list(list.reverse(c)),
    )
  })
}

type Columns =
  #(List(Float), List(Float), List(Float), List(Float))

/// Parses line after line, accumulating the price columns in reverse.
fn parse_lines(
  bytes: BitArray,
  line: Int,
  prev_ts: Option(Int),
  o: List(Float),
  h: List(Float),
  l: List(Float),
  c: List(Float),
) -> Result(Columns, String) {
  case bytes {
    <<>> -> Ok(#(o, h, l, c))
    <<"\n":utf8, rest:bytes>> | <<"\r\n":utf8, rest:bytes>> ->
      parse_lines(rest, line + 1, prev_ts, o, h, l, c)
    _ -> {
      use #(ts, open, high, low, close, rest) <- result.try(
        parse_candle(bytes)
        |> result.map_error(fn(e) {
          "line " <> int.to_string(line) <> ": " <> e
        }),
      )
      case prev_ts {
        Some(p) if ts <= p ->
          Error("line " <> int.to_string(line) <> ": timestamp not increasing")
        _ ->
          parse_lines(
            rest,
            line + 1,
            Some(ts),
            [open, ..o],
            [high, ..h],
            [low, ..l],
            [close, ..c],
          )
      }
    }
  }
}

/// Parses `ts,open,high,low,close,volume` and its line ending; returns the rest.
fn parse_candle(
  bytes: BitArray,
) -> Result(#(Int, Float, Float, Float, Float, BitArray), String) {
  use #(ts, rest) <- result.try(parse_timestamp(bytes))
  use #(open, rest) <- result.try(parse_decimal(rest))
  use #(high, rest) <- result.try(parse_decimal(rest))
  use #(low, rest) <- result.try(parse_decimal(rest))
  use #(close, rest) <- result.try(parse_decimal(rest))
  use rest <- result.try(skip_volume(rest, 0))
  Ok(#(ts, open, high, low, close, rest))
}

/// Parses a signed decimal integer followed by `,`.
pub fn parse_timestamp(bytes: BitArray) -> Result(#(Int, BitArray), String) {
  case bytes {
    <<"-":utf8, rest:bytes>> ->
      integer_digits(rest, 0, 0)
      |> result.map(fn(r) { #(0 - r.0, r.1) })
    _ -> integer_digits(bytes, 0, 0)
  }
}

fn integer_digits(
  bytes: BitArray,
  value: Int,
  count: Int,
) -> Result(#(Int, BitArray), String) {
  case bytes {
    <<d, rest:bytes>> if d >= 48 && d <= 57 ->
      integer_digits(rest, value * 10 + d - 48, count + 1)
    <<",":utf8, rest:bytes>> if count > 0 -> Ok(#(value, rest))
    _ -> Error("bad timestamp")
  }
}

/// Parses `[-]digits[.digits]` followed by `,`, exactly: `f64(m) / 10^k`.
pub fn parse_decimal(bytes: BitArray) -> Result(#(Float, BitArray), String) {
  case bytes {
    <<"-":utf8, rest:bytes>> ->
      int_part(rest, 0, 0)
      |> result.map(fn(r) { #(float.negate(r.0), r.1) })
    _ -> int_part(bytes, 0, 0)
  }
}

fn int_part(
  bytes: BitArray,
  m: Int,
  digits: Int,
) -> Result(#(Float, BitArray), String) {
  case bytes {
    <<d, rest:bytes>> if d >= 48 && d <= 57 ->
      int_part(rest, m * 10 + d - 48, digits + 1)
    <<".":utf8, rest:bytes>> if digits > 0 -> frac_part(rest, m, digits, 0)
    <<",":utf8, rest:bytes>> if digits > 0 -> decimal_value(m, digits, 0, rest)
    _ -> Error("bad price")
  }
}

fn frac_part(
  bytes: BitArray,
  m: Int,
  digits: Int,
  k: Int,
) -> Result(#(Float, BitArray), String) {
  case bytes {
    <<d, rest:bytes>> if d >= 48 && d <= 57 ->
      frac_part(rest, m * 10 + d - 48, digits + 1, k + 1)
    <<",":utf8, rest:bytes>> if k > 0 -> decimal_value(m, digits, k, rest)
    _ -> Error("bad price")
  }
}

fn decimal_value(
  m: Int,
  digits: Int,
  k: Int,
  rest: BitArray,
) -> Result(#(Float, BitArray), String) {
  case digits > 15 {
    True -> Error("price has more than 15 digits")
    False ->
      case k {
        0 -> Ok(#(int.to_float(m), rest))
        _ -> Ok(#(int.to_float(m) /. pow10(k), rest))
      }
  }
}

/// 10^k as an exact f64, for k in 1..15.
fn pow10(k: Int) -> Float {
  case k {
    1 -> 10.0
    2 -> 100.0
    3 -> 1000.0
    4 -> 10_000.0
    5 -> 100_000.0
    6 -> 1_000_000.0
    7 -> 10_000_000.0
    8 -> 100_000_000.0
    9 -> 1_000_000_000.0
    10 -> 10_000_000_000.0
    11 -> 100_000_000_000.0
    12 -> 1_000_000_000_000.0
    13 -> 10_000_000_000_000.0
    14 -> 100_000_000_000_000.0
    _ -> 1_000_000_000_000_000.0
  }
}

/// Skips the non-empty volume field and the line ending (`\n` or `\r\n`).
fn skip_volume(bytes: BitArray, length: Int) -> Result(BitArray, String) {
  case bytes {
    <<"\n":utf8, rest:bytes>> | <<"\r\n":utf8, rest:bytes>> if length > 0 ->
      Ok(rest)
    <<",":utf8, _:bytes>> -> Error("wrong field count")
    <<"\r":utf8, _:bytes>> | <<"\n":utf8, _:bytes>> | <<>> ->
      Error("missing volume or line ending")
    <<_, rest:bytes>> -> skip_volume(rest, length + 1)
    _ -> Error("bad volume")
  }
}
