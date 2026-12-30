///|
test "format_fixed6 SPEC 8.4 test vectors" {
  let cases : Array[(Double, String)] = [
    (0.0078125, "0.007812"),
    (-0.0078125, "-0.007812"),
    (2.5e-7, "0.000000"),
    (-2.5e-7, "-0.000000"),
    (5.0e-7, "0.000000"),
    (1.5e-6, "0.000002"),
    (123.4567885, "123.456789"),
    (-0.0, "-0.000000"),
    (1.0 / 3.0, "0.333333"),
    (-9375.958958, "-9375.958958"),
  ]
  for case in cases {
    let (x, want) = case
    assert_eq(@backtest.format_fixed6(x), want)
  }
}

///|
test "hex16 pads to 16 lowercase digits" {
  assert_eq(@backtest.hex16(0UL), "0000000000000000")
  assert_eq(@backtest.hex16(0xcbf29ce484222325UL), "cbf29ce484222325")
  assert_eq(@backtest.hex16(1.0.reinterpret_as_uint64()), "3ff0000000000000")
}
