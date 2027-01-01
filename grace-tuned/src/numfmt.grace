//! Exact number formatting for the results.

use std.bits
use std.math
use std.str

const MANTISSA_BITS: i64 = 52
const MILLION: i64 = 1000000
const LIMIT: f64 = 8796093022208.0 // 2^43

/// Divides the non-negative `value` by `2^shift`, rounding half to even.
fn shift_round_even(value: i64, shift: i64) -> i64 {
    if shift > 63 { return 0 }
    if shift == 0 { return value }
    let quotient = bits.lshr(value, shift)
    let rest = value - (quotient << shift)
    let half = 1 << (shift - 1)
    let above = bits.ugt(rest, half)
    let tie = rest == half && (quotient & 1) == 1
    if above || tie { quotient + 1 } else { quotient }
}

/// Returns `|x| * 10^6` rounded half to even from the exact binary value.
fn micros(x: f64) -> i64
    requires x < LIMIT && x > -LIMIT
{
    let raw = math.f64_to_bits(x)
    let fraction = raw & ((1 << MANTISSA_BITS) - 1)
    let biased = (raw >> MANTISSA_BITS) & 0x7FF
    let mantissa = if biased == 0 { fraction } else { fraction | (1 << MANTISSA_BITS) }
    let exponent = (if biased == 0 { 1 } else { biased }) - 1075

    // |x| * 10^6 = mantissa * 5^6 * 2^(exponent + 6). The product needs 67 bits:
    // drop 4 and keep in the lowest bit whether anything was lost.
    let high = bits.mul_u128_hi(mantissa, 15625)
    let low = bits.mul_wrap(mantissa, 15625)
    let lost = if (low & 15) != 0 { 1 } else { 0 }
    let product = (high << 60) | bits.lshr(low, 4) | lost
    shift_round_even(product, -(exponent + 6) - 4)
}

/// Formats `x` (below 2^43 in size) with 6 decimals, ties to even, keeping the
/// sign of negative zero.
pub fn fixed6(x: f64) -> str {
    let q = micros(x)
    let sign = if math.f64_to_bits(x) < 0 { "-" } else { "" }
    "$sign${q / MILLION}.${str.pad_left(str.from_i64(q % MILLION), 6, "0")}"
}

/// Formats 64 bits as 16 lowercase hexadecimal digits.
pub fn hex16(value: u64) -> str {
    let digits = b"0123456789abcdef"
    var out = StringBuilder.with_capacity(16)
    for i in 0..16 {
        let nibble = (value >> ((60 - 4 * i) as u64)) & 15
        out.push_byte(digits[nibble as i64])
    }
    out.finish()
}

test "fixed6 follows the specification vectors" {
    assert fixed6(0.0078125) == "0.007812"
    assert fixed6(-0.0078125) == "-0.007812"
    assert fixed6(2.5e-7) == "0.000000"
    assert fixed6(-2.5e-7) == "-0.000000"
    assert fixed6(5e-7) == "0.000000"
    assert fixed6(1.5e-6) == "0.000002"
    assert fixed6(123.4567885) == "123.456789"
    assert fixed6(math.f64_from_bits(1 << 63)) == "-0.000000"
    assert fixed6(1.0 / 3.0) == "0.333333"
}

test "fixed6 at the ends of its range" {
    assert fixed6(0.0) == "0.000000"
    assert fixed6(math.f64_from_bits(1)) == "0.000000"
    assert fixed6(0.0234375) == "0.023438"
    assert fixed6(-9375.5) == "-9375.500000"
    assert fixed6(8796093022207.5) == "8796093022207.500000"
}

test "hex16 pads with zeros" {
    assert hex16(0) == "0000000000000000"
    assert hex16(0xcbf29ce484222325) == "cbf29ce484222325"
    assert hex16(math.f64_to_bits(1.0) as u64) == "3ff0000000000000"
}
