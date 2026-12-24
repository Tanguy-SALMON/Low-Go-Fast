## Number formatting and hashing (SPEC sections 8.3 and 8.4).

{.used.} # imported by tall.nim only for its tests

import std/unittest
import langbench/[fnv, numfmt]

suite "formatFixed6":
  test "vectors of the SPEC":
    check formatFixed6(0.0078125) == "0.007812"
    check formatFixed6(-0.0078125) == "-0.007812"
    check formatFixed6(2.5e-7) == "0.000000"
    check formatFixed6(-2.5e-7) == "-0.000000"
    check formatFixed6(5e-7) == "0.000000"
    check formatFixed6(1.5e-6) == "0.000002"
    check formatFixed6(123.4567885) == "123.456789"
    check formatFixed6(-0.0) == "-0.000000"
    check formatFixed6(1.0 / 3.0) == "0.333333"

  test "ties go to the even digit":
    check formatFixed6(0.0234375) == "0.023438" # 0.0234375 exactly
    check formatFixed6(1.0078125) == "1.007812"

  test "carry into the integer part":
    check formatFixed6(0.9999999) == "1.000000"
    check formatFixed6(-99.99999999) == "-100.000000"

  test "extreme magnitudes":
    check formatFixed6(0.0) == "0.000000"
    check formatFixed6(5e-324) == "0.000000"
    check formatFixed6(1e-6) == "0.000001"
    check formatFixed6(0.5) == "0.500000"
    check formatFixed6(0.984375) == "0.984375"
    check formatFixed6(2251799813685248.5) == "2251799813685248.500000"
    check formatFixed6(1e18) == "1000000000000000000.000000"

  test "values that cannot be written are refused":
    expect ValueError: discard formatFixed6(NaN)
    expect ValueError: discard formatFixed6(Inf)
    expect ValueError: discard formatFixed6(1e19)

suite "hexadecimal and hash":
  test "bits are zero-padded lowercase hexadecimal":
    check bitsHex(1.0) == "3ff0000000000000"
    check bitsHex(0.0) == "0000000000000000"
    check hex16(0xAB'u64) == "00000000000000ab"

  test "FNV-1a reference values":
    var hash = FnvOffset
    check hex16(hash) == "cbf29ce484222325"
    hash.addByte(uint8(ord('a')))
    check hex16(hash) == "af63dc4c8601ec8c"

  test "a 64-bit value is fed least significant byte first":
    var whole, bytes = FnvOffset
    whole.addUint64(0x0102'u64)
    for b in [2'u8, 1, 0, 0, 0, 0, 0, 0]:
      bytes.addByte(b)
    check whole == bytes
