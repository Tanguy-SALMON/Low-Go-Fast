## Candle file parsing (SPEC section 3).

{.used.} # imported by tall.nim only for its tests

import std/unittest
import langbench/candles

const Good = "60,1.5,2.5,0.5,2.0,10\n120,2.0,3.0,1.0,2.5,20\n"

suite "parseCandles":
  test "reads every field":
    let series = parseCandles("ABC", Good)
    check series.symbol == "ABC"
    check series.len == 2
    check series.time == @[60, 120]
    check series.open == @[1.5, 2.0]
    check series.high == @[2.5, 3.0]
    check series.low == @[0.5, 1.0]
    check series.close == @[2.0, 2.5]

  test "accepts CRLF, empty lines and a missing final line feed":
    let series = parseCandles("ABC", "60,1,2,1,2,5\r\n\r\n\n120,1,2,1,2,5")
    check series.time == @[60, 120]

  test "refuses malformed lines":
    for line in ["180,1,2,1,2", "180,1,2,1,2,5,6", "180,1,2,1,2,",
        "180,1,x,1,2,5", "180,,2,1,2,5", "120,1,2,1,2,5", "60,1,2,1,2,5",
        "abc"]:
      checkpoint line
      expect CandleError: discard parseCandles("ABC", Good & line & "\n")

  test "names the file and the line in the error":
    try:
      discard parseCandles("ABC", Good & "bad\n")
      fail()
    except CandleError as e:
      check e.msg == "ABC.csv line 3: expected 6 fields, got 1"

suite "loadCandles":
  test "refuses a missing folder":
    expect OSError: discard loadCandles("no-such-folder")
