## Strict number parsing (SPEC section 3).

{.used.} # imported by tall.nim only for its tests

import std/unittest
import langbench/parsing

suite "parsePrice":
  test "gives the correctly rounded value":
    check parsePrice("0.1902") == 0.1902
    check parsePrice("78151.78") == 78151.78
    check parsePrice("-1.5") == -1.5
    check parsePrice("42") == 42.0
    check parsePrice("0.07464") == 0.07464
    check parsePrice("123456789012.345") == 123456789012.345

  test "refuses malformed numbers":
    for text in ["", "-", ".", "1.", ".5", "1.2.3", "1e5", "+1", " 1", "1_0",
        "--1", "nan", "1234567890123456"]:
      checkpoint text
      expect ValueError: discard parsePrice(text)

suite "parseInteger":
  test "parses signed integers":
    check parseInteger("1793796180") == 1793796180
    check parseInteger("-12") == -12
    check parseInteger("0") == 0

  test "refuses anything else":
    for text in ["", "-", "+1", "1.0", "1_000", "a", "1 ",
        "1234567890123456789"]:
      checkpoint text
      expect ValueError: discard parseInteger(text)
