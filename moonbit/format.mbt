///|
/// `v` as 16 lowercase hex digits, zero-padded.
pub fn hex16(v : UInt64) -> String {
  let digits = "0123456789abcdef"
  let sb = StringBuilder(capacity=16)
  for i = 60; i >= 0; i = i - 4 {
    sb.write_char(digits[((v >> i) & 0xfUL).to_int()].unsafe_to_char())
  }
  sb.to_string()
}

///|
/// Shift `p` right by `s >= 1` bits, rounding half to even on the bits shifted out.
fn shr_round_half_even(p : @bigint.BigInt, s : Int32) -> @bigint.BigInt {
  let q = p >> s
  let rem = p - (q << s)
  let half = @bigint.BigInt::from_int(1) << (s - 1)
  let c = rem.compare(half)
  if c > 0 || (c == 0 && !(q & 1N).is_zero()) {
    q + 1N
  } else {
    q
  }
}

///|
/// The exact binary value of `x`, correctly rounded to 6 decimals (ties to
/// even), with a `-` whenever the sign bit is set (SPEC 8.4).
pub fn format_fixed6(x : Double) -> String {
  let bits = x.reinterpret_as_uint64()
  let negative = bits >> 63 != 0UL
  let biased = ((bits >> 52) & 0x7ffUL).to_int()
  let frac = bits & 0xfffffffffffffUL
  // |x| = m * 2^e
  let (m, e) = if biased == 0 {
    (frac, -1074)
  } else {
    (frac | 0x10000000000000UL, biased - 1075)
  }
  let p = @bigint.BigInt::from_uint64(m) * 15625N
  let shift = e + 6
  let q = if shift < 0 { shr_round_half_even(p, -shift) } else { p << shift }
  let (int_part, frac_part) = q.div_rem(1000000N)
  let frac_str = frac_part.to_string()
  let sb = StringBuilder()
  if negative {
    sb.write_char('-')
  }
  sb.write_string(int_part.to_string())
  sb.write_char('.')
  for _ in frac_str.length()..<6 {
    sb.write_char('0')
  }
  sb.write_string(frac_str)
  sb.to_string()
}
