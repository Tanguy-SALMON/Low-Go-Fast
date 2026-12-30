//// Number formatting for the results file (SPEC section 8).

import gleam/int
import gleam/string

/// The 64 bits of an f64 as an unsigned integer.
pub fn float_bits(x: Float) -> Int {
  let assert <<bits:int-size(64)>> = <<x:float-size(64)>>
  bits
}

/// An unsigned 64-bit value as 16 lowercase hex digits, zero-padded.
pub fn hex16(v: Int) -> String {
  int.to_base16(v)
  |> string.lowercase
  |> string.pad_start(16, "0")
}

/// The exact binary value of `x` correctly rounded to 6 decimals (ties to
/// even), with `-` whenever the sign bit is set. Finite inputs only.
pub fn fixed6(x: Float) -> String {
  let assert <<sign:1, exponent:11, fraction:52>> = <<x:float-size(64)>>
  // |x| = m * 2^e
  let #(m, e) = case exponent {
    0 -> #(fraction, -1074)
    _ -> #(fraction + 0x10000000000000, exponent - 1075)
  }
  // |x| * 10^6 = m * 15625 * 2^(e + 6)
  let p = m * 15_625
  let shift = e + 6
  let q = case shift >= 0 {
    True -> int.bitwise_shift_left(p, shift)
    False -> shift_right_even(p, 0 - shift)
  }
  let prefix = case sign {
    1 -> "-"
    _ -> ""
  }
  prefix
  <> int.to_string(q / 1_000_000)
  <> "."
  <> string.pad_start(int.to_string(q % 1_000_000), 6, "0")
}

/// `p / 2^s` rounded half to even, for `s >= 1`.
fn shift_right_even(p: Int, s: Int) -> Int {
  let q = int.bitwise_shift_right(p, s)
  let rest = p - int.bitwise_shift_left(q, s)
  let half = int.bitwise_shift_left(1, s - 1)
  case rest > half || rest == half && q % 2 == 1 {
    True -> q + 1
    False -> q
  }
}
