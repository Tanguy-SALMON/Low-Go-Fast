## Simulation and threading on a small synthetic series (SPEC sections 5 and 7).

{.used.} # imported by tall.nim only for its tests

import std/unittest
import langbench/[candles, fnv, grid, runner, simulation]

func smallSetting(hold = 60; ktgtT = 40): Setting =
  ## Short periods, so that a short series is enough. Warm-up is 14 bars.
  Setting(fast: 2, slow: 4, slopeLen: 4, slopeMinC: 10, brk: 3, rsiN: 3,
    rsiHi: 101, kstopT: 15, ktgtT: ktgtT, hold: hold)

func trend(bars: int; step: float): Series =
  ## A straight line from 100: each bar opens on the previous close and moves by
  ## `step`, so its range and its ATR are `abs(step)`.
  result = Series(symbol: "TREND")
  for i in 0 ..< bars:
    let
      open = 100.0 + float(i) * step
      close = open + step
    result.time.add i
    result.open.add open
    result.close.add close
    result.high.add max(open, close)
    result.low.add min(open, close)

func tradeHash(trades: openArray[(int, int, int)]): uint64 =
  ## Hash of (entry bar, exit bar, side byte) trades.
  result = FnvOffset
  for (entry, exit, side) in trades:
    result.addUint64(uint64(entry))
    result.addUint64(uint64(exit))
    result.addByte(uint8(side))

func run(series: Series; setting: Setting): UnitResult =
  ## Runs one unit with its own buffers.
  var scratch = initScratch(series.len)
  runUnit(series, setting, scratch)

suite "runUnit":
  test "a rising line is bought and reaches its target":
    # Signal at 14, fill at the open of 15 (115), target 119 reached on bar 18;
    # the next signal on that bar is filled at 19, the last bar.
    let unit = run(trend(20, 1.0), smallSetting())
    check unit.trades == 2
    check unit.wins == 2
    check unit.hash == tradeHash([(15, 18, 1), (19, 19, 1)])

  test "a falling line is sold short":
    let unit = run(trend(20, -1.0), smallSetting())
    check unit.hash == tradeHash([(15, 18, 2), (19, 19, 2)])
    check unit.wins == 2

  test "the entry bar counts in the holding time":
    let unit = run(trend(18, 1.0), smallSetting(hold = 2))
    check unit.hash == tradeHash([(15, 16, 1), (17, 17, 1)])

  test "a bar that touches both levels exits at the stop":
    var series = trend(16, 1.0)
    series.high[15] = 200.0
    series.low[15] = 1.0
    let unit = run(series, smallSetting())
    check unit.trades == 1
    check unit.wins == 0
    let ratio = (113.5 - 115.0) / 115.0
    let gross = ratio * 10000.0
    check unit.net == gross - 10.0

  test "a gap through the stop fills at the open":
    var series = trend(17, 1.0)
    series.open[16] = 90.0
    series.low[16] = 90.0
    let unit = run(series, smallSetting())
    let ratio = (90.0 - 115.0) / 115.0
    let gross = ratio * 10000.0
    check unit.net == gross - 10.0

  test "too few bars give no trade":
    let unit = run(trend(15, 1.0), smallSetting())
    check unit == UnitResult(hash: FnvOffset)

suite "runUnits":
  test "the results do not depend on the number of threads":
    let
      series = @[trend(400, 0.1), trend(300, -0.1)]
      settings = buildGrid().everyNth(100)
      expected = runUnits(series, settings, 1)
    check expected.len == 48
    check runUnits(series, settings, 3) == expected
    check runUnits(series, settings, 100) == expected
