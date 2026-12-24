/// Formats a finite value with 6 decimals: the exact binary value, rounded once, ties to even. The sign
/// bit always shows, so a tiny negative prints `-0.000000`.
///
/// With `|x| = m * 2^e`, `|x| * 10^6 = m * 15625 * 2^(e + 6)`, which only needs a shift.
/// - Precondition: `|value| < 2^100`, so that the scaled integer fits in 128 bits.
func formatFixed6(_ value: Double) -> String {
    precondition(value.magnitude < 0x1p100, "value out of the range of formatFixed6")
    // Smallest exponent field is 1: subnormals have the same scale and no hidden bit.
    let isNormal = value.exponentBitPattern != 0
    let significand = value.significandBitPattern | (isNormal ? 1 << 52 : 0)
    let exponent = Int(max(value.exponentBitPattern, 1)) - 1075

    let product = UInt128(significand) * 15625
    let shift = exponent + 6
    let scaled = shift < 0 ? shiftRightRoundingToEven(product, by: -shift) : product << shift

    let (units, millionths) = scaled.quotientAndRemainder(dividingBy: 1_000_000)
    return (value.sign == .minus ? "-" : "") + "\(units)." + leftPad(String(millionths), to: 6)
}

/// `value / 2^count` rounded to the nearest integer, ties to even; `value < 2^67` and `count >= 1`.
private func shiftRightRoundingToEven(_ value: UInt128, by count: Int) -> UInt128 {
    guard count < 128 else { return 0 }
    let quotient = value >> count
    let remainder = value - (quotient << count)
    let half = UInt128(1) << (count - 1)
    let roundsUp = remainder > half || (remainder == half && !quotient.isMultiple(of: 2))
    return roundsUp ? quotient + 1 : quotient
}

/// 16 lowercase hexadecimal digits, zero-padded.
func formatHex(_ value: UInt64) -> String {
    leftPad(String(value, radix: 16), to: 16)
}

private func leftPad(_ digits: String, to width: Int) -> String {
    String(repeating: "0", count: max(0, width - digits.utf8.count)) + digits
}
