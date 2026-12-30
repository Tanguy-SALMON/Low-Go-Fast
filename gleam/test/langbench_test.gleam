//// Unit tests, run by `gleam test`. No test framework (standard library
//// only): each test uses `assert`, which crashes on failure, and `main` runs them.

import gleam/int
import gleam/io
import gleam/list
import langbench
import langbench/array
import langbench/candles
import langbench/fnv
import langbench/format
import langbench/grid
import langbench/indicators

pub fn main() -> Nil {
  let tests = [
    #("parse_decimal", parse_decimal_test),
    #("parse_timestamp", parse_timestamp_test),
    #("parse_csv", parse_csv_test),
    #("parse_csv_errors", parse_csv_errors_test),
    #("parse_args", parse_args_test),
    #("ema", ema_test),
    #("atr", atr_test),
    #("rsi", rsi_test),
    #("slope", slope_test),
    #("channel", channel_test),
    #("fixed6", fixed6_test),
    #("hex", hex_test),
    #("fnv", fnv_test),
    #("grid", grid_test),
  ]
  list.each(tests, fn(t) {
    t.1()
    io.println("ok " <> t.0)
  })
  io.println("all " <> int.to_string(list.length(tests)) <> " tests passed")
}

fn floats(xs: List(Float)) -> array.Array(Float) {
  array.from_list(xs)
}

fn to_list(a: array.Array(Float), from: Int) -> List(Float) {
  list.drop(do_list(a, array.size(a) - 1, []), from)
}

fn do_list(a: array.Array(Float), i: Int, acc: List(Float)) -> List(Float) {
  case i < 0 {
    True -> acc
    False -> do_list(a, i - 1, [array.get(a, i), ..acc])
  }
}

pub fn parse_decimal_test() -> Nil {
  assert candles.parse_decimal(<<"0.1902,x":utf8>>)
    == Ok(#(0.1902, <<"x":utf8>>))
  assert candles.parse_decimal(<<"-12.5,":utf8>>) == Ok(#(-12.5, <<>>))
  assert candles.parse_decimal(<<"42,":utf8>>) == Ok(#(42.0, <<>>))
  // f64(1) / 10 is the correctly rounded 0.1
  assert candles.parse_decimal(<<"0.1,":utf8>>) == Ok(#(0.1, <<>>))
  assert candles.parse_decimal(<<"1.,":utf8>>) |> is_error
  assert candles.parse_decimal(<<".5,":utf8>>) |> is_error
  assert candles.parse_decimal(<<"1e5,":utf8>>) |> is_error
  assert candles.parse_decimal(<<"-,":utf8>>) |> is_error
  assert candles.parse_decimal(<<"1234567890.1234567,":utf8>>) |> is_error
}

pub fn parse_timestamp_test() -> Nil {
  assert candles.parse_timestamp(<<"1793796180,":utf8>>)
    == Ok(#(1_793_796_180, <<>>))
  assert candles.parse_timestamp(<<"-5,":utf8>>) == Ok(#(-5, <<>>))
  assert candles.parse_timestamp(<<"12a,":utf8>>) |> is_error
}

pub fn parse_csv_test() -> Nil {
  let assert Ok(s) =
    candles.parse_csv("ZQX", <<
      "1,0.5,0.7,0.4,0.6,10\r\n\n2,0.6,0.8,0.5,0.7,1.5\n":utf8,
    >>)
  assert s.symbol == "ZQX"
  assert s.bars == 2
  assert to_list(s.open, 0) == [0.5, 0.6]
  assert to_list(s.high, 0) == [0.7, 0.8]
  assert to_list(s.low, 0) == [0.4, 0.5]
  assert to_list(s.close, 0) == [0.6, 0.7]
}

pub fn parse_csv_errors_test() -> Nil {
  // non-increasing timestamp, missing volume, extra field, bad char, no newline
  assert candles.parse_csv("X", <<"2,1,1,1,1,1\n2,1,1,1,1,1\n":utf8>>)
    |> is_error
  assert candles.parse_csv("X", <<"1,1,1,1,1,\n":utf8>>) |> is_error
  assert candles.parse_csv("X", <<"1,1,1,1,1,1,1\n":utf8>>) |> is_error
  assert candles.parse_csv("X", <<"1,1,1,x,1,1\n":utf8>>) |> is_error
  assert candles.parse_csv("X", <<"1,1,1,1,1\n":utf8>>) |> is_error
  assert candles.parse_csv("X", <<"1,1,1,1,1,1":utf8>>) |> is_error
}

pub fn parse_args_test() -> Nil {
  assert langbench.parse_args(["d", "o", "10"])
    == Ok(langbench.Args("d", "o", 10, 1))
  assert langbench.parse_args(["d", "o", "1", "16"])
    == Ok(langbench.Args("d", "o", 1, 16))
  assert langbench.parse_args(["d", "o"]) |> is_error
  assert langbench.parse_args(["d", "o", "0"]) |> is_error
  assert langbench.parse_args(["d", "o", "1", "0"]) |> is_error
  assert langbench.parse_args(["d", "o", "x"]) |> is_error
  assert langbench.parse_args(["d", "o", "1", "2", "3"]) |> is_error
}

pub fn ema_test() -> Nil {
  // seed (1+2+3)/3 = 2, alpha = 0.5: 2 + 0.5*(4-2) = 3, 3 + 0.5*(6-3) = 4.5
  let e = indicators.ema(floats([1.0, 2.0, 3.0, 4.0, 6.0]), 5, 3)
  assert to_list(e, 2) == [2.0, 3.0, 4.5]
}

pub fn atr_test() -> Nil {
  // every bar: high 2, low 1, close 1.5 -> TR = 1 everywhere, ATR = 1
  let n = 17
  let h = floats(list.repeat(2.0, n))
  let l = floats(list.repeat(1.0, n))
  let c = floats(list.repeat(1.5, n))
  assert to_list(indicators.atr(h, l, c, n), 14) == [1.0, 1.0, 1.0]
  // a gap: TR = |H - previous close| when it is the largest
  let gap = floats([1.0, 5.0])
  assert indicators.true_range(gap, floats([1.0, 4.5]), floats([1.0, 4.8]), 1)
    == 4.0
}

pub fn rsi_test() -> Nil {
  assert indicators.rsi_value(0.0, 0.0) == 50.0
  assert indicators.rsi_value(1.0, 0.0) == 100.0
  assert indicators.rsi_value(1.0, 1.0) == 50.0
  // closes 1,2,1 with n = 2: AG = 0.5, AL = 0.5 -> 50
  // next close 3 (gain 2): AG = (0.5*1 + 2)/2 = 1.25, AL = 0.25 -> 100 - 100/6
  let r = indicators.rsi(floats([1.0, 2.0, 1.0, 3.0]), 4, 2)
  assert to_list(r, 2) == [50.0, 100.0 -. 100.0 /. 6.0]
}

pub fn slope_test() -> Nil {
  // closes 1,2,3: slope 1 per bar; at bar 2: 1 / 3 * 10000
  let s = indicators.slope(floats([1.0, 2.0, 3.0, 5.0]), 4, 3)
  assert to_list(s, 2) == [1.0 /. 3.0 *. 10_000.0, 1.5 /. 5.0 *. 10_000.0]
}

pub fn channel_test() -> Nil {
  let v = floats([3.0, 1.0, 4.0, 1.0, 5.0])
  assert to_list(indicators.channel_high(v, 5, 2), 2) == [3.0, 4.0, 4.0]
  assert to_list(indicators.channel_low(v, 5, 2), 2) == [1.0, 1.0, 1.0]
}

pub fn fixed6_test() -> Nil {
  assert format.fixed6(0.0078125) == "0.007812"
  assert format.fixed6(-0.0078125) == "-0.007812"
  assert format.fixed6(2.5e-7) == "0.000000"
  assert format.fixed6(-2.5e-7) == "-0.000000"
  assert format.fixed6(5.0e-7) == "0.000000"
  assert format.fixed6(1.5e-6) == "0.000002"
  assert format.fixed6(123.4567885) == "123.456789"
  assert format.fixed6(-0.0) == "-0.000000"
  assert format.fixed6(1.0 /. 3.0) == "0.333333"
  assert format.fixed6(-9375.958958) == "-9375.958958"
  assert format.fixed6(5.0e20) == "500000000000000000000.000000"
}

pub fn hex_test() -> Nil {
  assert format.hex16(0xab) == "00000000000000ab"
  assert format.hex16(format.float_bits(1.0)) == "3ff0000000000000"
  assert format.hex16(format.float_bits(-0.0)) == "8000000000000000"
}

pub fn fnv_test() -> Nil {
  assert format.hex16(fnv.offset) == "cbf29ce484222325"
  // FNV-1a 64 of "a"
  assert fnv.byte(fnv.offset, 0x61) == 0xaf63dc4c8601ec8c
  // two different trades give different hashes, and stay within 64 bits
  let h = fnv.trade(fnv.offset, 10, 70, 1)
  assert h != fnv.trade(fnv.offset, 10, 70, 2)
  assert h >= 0 && h < 0x10000000000000000
}

pub fn grid_test() -> Nil {
  let all = grid.settings(1)
  assert list.length(all) == 2304
  assert grid.setting(0)
    == grid.Setting(0, 5, 50, 20, 10, 20, 9, 70, 15, 20, 60)
  assert grid.setting(1).hold == 240
  assert grid.setting(2).ktgt_t == 40
  assert grid.setting(2303)
    == grid.Setting(2303, 20, 200, 40, 40, 40, 14, 80, 25, 40, 240)
  assert list.length(grid.settings(16)) == 144
}

fn is_error(r: Result(a, e)) -> Bool {
  case r {
    Ok(_) -> False
    Error(_) -> True
  }
}
