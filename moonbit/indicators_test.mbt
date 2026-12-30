///|
fn series(closes : Array[Double]) -> @backtest.Candles {
  {
    open: FixedArray::from_array(closes),
    high: FixedArray::from_array(closes.map(c => c + 1.0)),
    low: FixedArray::from_array(closes.map(c => c - 1.0)),
    close: FixedArray::from_array(closes),
  }
}

///|
test "ema seeds with the mean then smooths" {
  let close : FixedArray[Double] = [1.0, 2.0, 3.0, 6.0]
  let out = FixedArray::make(4, 0.0)
  @backtest.ema(close, 3, out)
  assert_eq(out[2], 2.0)
  // alpha = 0.5: 2 + 0.5 * (6 - 2)
  assert_eq(out[3], 4.0)
}

///|
test "atr is the Wilder average of true ranges" {
  // Constant closes: every true range is high - low = 2.
  let c = series(Array::make(16, 10.0))
  let out = FixedArray::make(16, 0.0)
  @backtest.atr(c, out)
  assert_eq(out[14], 2.0)
  assert_eq(out[15], 2.0)
}

///|
test "rsi_value edge cases" {
  assert_eq(@backtest.rsi_value(0.0, 0.0), 50.0)
  assert_eq(@backtest.rsi_value(1.0, 0.0), 100.0)
  assert_eq(@backtest.rsi_value(1.0, 1.0), 50.0)
  assert_eq(@backtest.rsi_value(1.0, 3.0), 25.0)
}

///|
test "rsi of a rising series is 100" {
  let close : FixedArray[Double] = [1.0, 2.0, 3.0, 4.0]
  let out = FixedArray::make(4, 0.0)
  @backtest.rsi(close, 2, out)
  assert_eq(out[2], 100.0)
  assert_eq(out[3], 100.0)
}

///|
test "slope of a line is its step in bps of the close" {
  let close : FixedArray[Double] = [100.0, 101.0, 102.0, 103.0]
  let out = FixedArray::make(4, 0.0)
  @backtest.slope(close, 4, out)
  // slope 1.0 per bar, divided by close 103, times 10000
  assert_eq(out[3], 1.0 / 103.0 * 10000.0)
}

///|
test "channel excludes the current bar" {
  let c = series([1.0, 5.0, 3.0, 2.0, 9.0])
  let hh = FixedArray::make(5, 0.0)
  let ll = FixedArray::make(5, 0.0)
  @backtest.channel(c, 2, hh, ll)
  assert_eq(hh[2], 6.0)
  assert_eq(ll[2], 0.0)
  assert_eq(hh[4], 4.0)
  assert_eq(ll[4], 1.0)
}

///|
test "grid has 2304 settings in generation order" {
  let grid = @backtest.build_grid()
  assert_eq(grid.length(), @backtest.GRID_SIZE)
  assert_eq(grid[0].hold, 60)
  assert_eq(grid[1].hold, 240)
  assert_eq(grid[2303].fast, 20)
  assert_eq(grid[2303].sid, 2303)
}

///|
test "fnv of a unit with no trade is the offset" {
  let r = @backtest.run_unit(
    series(Array::make(30, 10.0)),
    @backtest.build_grid()[0],
    @backtest.Scratch::new(30),
  )
  assert_eq(r.trades, 0)
  assert_eq(r.hash, 0xcbf29ce484222325UL)
}
