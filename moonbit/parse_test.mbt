///|
test "parse_decimal is exact" {
  assert_eq(@backtest.parse_decimal(b"1.5"[:]), 1.5)
  assert_eq(@backtest.parse_decimal(b"-0.25"[:]), -0.25)
  assert_eq(@backtest.parse_decimal(b"123"[:]), 123.0)
  assert_eq(@backtest.parse_decimal(b"0.1"[:]), 1.0 / 10.0)
  assert_eq(@backtest.parse_decimal(b"1.2345678"[:]), 12345678.0 / 10000000.0)
  assert_eq(
    @backtest.parse_decimal(b"-0"[:]).reinterpret_as_uint64(),
    0x8000000000000000UL,
  )
}

///|
test "parse_decimal rejects malformed numbers" {
  for
    bad in ["", "-", "1.", ".5", "1a", "1.2.3", "+1", "1e5", "1234567890123456"] {
    let bytes = @utf8.encode(bad)
    assert_true(fails(() => ignore(@backtest.parse_decimal(bytes[:]))), msg=bad)
  }
}

///|
test "parse_int64" {
  assert_eq(@backtest.parse_int64(b"1700000000"[:]), 1700000000L)
  assert_eq(@backtest.parse_int64(b"-42"[:]), -42L)
  assert_true(fails(() => ignore(@backtest.parse_int64(b"12x"[:]))))
  assert_true(fails(() => ignore(@backtest.parse_int64(b""[:]))))
}

///|
test "parse_candles reads lines, strips CR, skips empty lines" {
  let c = @backtest.parse_candles(
    b"1,1.0,2.0,0.5,1.5,10\r\n\n2,1.5,2.5,1.0,2.0,7\n"[:],
  )
  assert_eq(c.length(), 2)
  assert_eq(c.open[1], 1.5)
  assert_eq(c.high[0], 2.0)
  assert_eq(c.low[1], 1.0)
  assert_eq(c.close[0], 1.5)
}

///|
test "parse_candles rejects violations with the line number" {
  let cases : Array[(Bytes, Int32)] = [
    (b"1,1,1,1,1,1\n1,1,1,1,1,1\n", 2), // timestamp not increasing
    (b"1,1,1,1,1\n", 1), // 5 fields
    (b"1,1,1,1,1,1,1\n", 1), // 7 fields
    (b"1,1,1,1,1,\n", 1), // empty volume
    (b"1,1,1,1,1,1\n2,1,x,1,1,1\n", 2), // bad character
  ]
  for case in cases {
    let (data, line) = case
    match (Ok(@backtest.parse_candles(data[:])) catch { e => Err(e) }) {
      Err(@backtest.ParseError(line=got, ..)) => assert_eq(got, line)
      Ok(_) => fail("expected a ParseError")
    }
  }
}

///|
/// Whether `f` raises a `ParseError`.
fn fails(f : () -> Unit raise @backtest.ParseError) -> Bool {
  try f() catch {
    _ => true
  } noraise {
    _ => false
  }
}
