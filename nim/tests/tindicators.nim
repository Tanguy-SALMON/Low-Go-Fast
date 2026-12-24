## Indicators on small series worked out by hand (SPEC section 4).

{.used.} # imported by tall.nim only for its tests

import std/unittest
import langbench/indicators

const Unset = -1.0 ## Marks the entries an indicator must not write.

func blank(n: int): seq[float] =
  ## An output array where every entry is `Unset`.
  result = newSeq[float](n)
  for x in result.mitems: x = Unset

suite "indicators":
  test "EMA starts from the mean":
    var dest = blank(5)
    dest.ema([1.0, 2.0, 3.0, 5.0, 4.0], 3) # alpha = 0.5
    check dest == @[Unset, Unset, 2.0, 3.5, 3.75]

  test "ATR is seeded with 14 true ranges, gaps included":
    var highs, lows, closes = newSeq[float](16)
    for i in 0 ..< 16:
      highs[i] = 11.0
      lows[i] = 9.0
      closes[i] = 10.0
    highs[15] = 26.0 # true range 16 against the previous close
    lows[15] = 25.0
    var dest = blank(16)
    dest.atr(highs, lows, closes)
    check dest[13] == Unset
    check dest[14] == 2.0
    check dest[15] == 3.0 # (2 * 13 + 16) / 14

  test "RSI of mixed, flat and rising series":
    var dest = blank(4)
    dest.rsi([1.0, 2.0, 1.0, 2.0], 2)
    check dest == @[Unset, Unset, 50.0, 75.0]
    dest.rsi([3.0, 3.0, 3.0, 3.0], 2)
    check dest[2 .. 3] == @[50.0, 50.0]
    dest.rsi([1.0, 2.0, 3.0, 4.0], 2)
    check dest[2 .. 3] == @[100.0, 100.0]

  test "slope of a straight line":
    check slopeWeights(4) == @[-1.5, -0.5, 0.5, 1.5]
    var dest = blank(5)
    dest.slope([1.0, 2.0, 3.0, 4.0, 5.0], 3)
    check dest[0 .. 1] == @[Unset, Unset]
    check dest[3] == 2500.0 # one per bar over a close of 4
    check dest[4] == 2000.0

  test "channel excludes the current bar":
    var top, bottom = blank(4)
    channel(top, bottom, [5.0, 7.0, 6.0, 9.0], [4.0, 3.0, 5.0, 1.0], 2)
    check top == @[Unset, Unset, 7.0, 7.0]
    check bottom == @[Unset, Unset, 3.0, 3.0]

  test "a series shorter than the period is left alone":
    var dest = blank(2)
    dest.ema([1.0, 2.0], 3)
    dest.rsi([1.0, 2.0], 2)
    dest.atr([1.0, 2.0], [1.0, 2.0], [1.0, 2.0])
    dest.slope([1.0, 2.0], 3)
    check dest == @[Unset, Unset]
