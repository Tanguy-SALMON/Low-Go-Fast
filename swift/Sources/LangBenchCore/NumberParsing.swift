/// The ASCII bytes the candle format uses.
enum Ascii {
    static let lineFeed = UInt8(ascii: "\n")
    static let carriageReturn = UInt8(ascii: "\r")
    static let comma = UInt8(ascii: ",")
    static let minus = UInt8(ascii: "-")
    static let dot = UInt8(ascii: ".")
    static let zero = UInt8(ascii: "0")
    static let nine = UInt8(ascii: "9")
}

/// Exact powers of ten, `10^0 ... 10^15`.
private let powersOfTen: [Double] = [
    1, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15,
]

/// Most digits a price may have: any 15-digit integer converts to `Double` exactly.
private let maximumDigits = 15

/// Parses `[-]digits`; `nil` on anything else or on overflow.
func parseInteger(_ text: ArraySlice<UInt8>) -> Int? {
    let isNegative = text.first == Ascii.minus
    let digits = isNegative ? text.dropFirst() : text
    guard !digits.isEmpty else { return nil }
    var value = 0
    for byte in digits {
        guard byte >= Ascii.zero, byte <= Ascii.nine else { return nil }
        let (scaled, scaleOverflow) = value.multipliedReportingOverflow(by: 10)
        let (sum, sumOverflow) = scaled.addingReportingOverflow(Int(byte - Ascii.zero))
        guard !scaleOverflow, !sumOverflow else { return nil }
        value = sum
    }
    return isNegative ? -value : value
}

/// Parses `[-]digits[.digits]` with at most 15 digits to the nearest `Double`; `nil` on anything else.
///
/// The digits form an exact integer and the power of ten is exact, so the single division is
/// correctly rounded.
func parseDecimal(_ text: ArraySlice<UInt8>) -> Double? {
    let isNegative = text.first == Ascii.minus
    var mantissa = 0
    var digitCount = 0
    var digitsBeforeDot: Int?
    for byte in isNegative ? text.dropFirst() : text {
        if byte == Ascii.dot {
            guard digitsBeforeDot == nil, digitCount > 0 else { return nil }
            digitsBeforeDot = digitCount
        } else {
            guard byte >= Ascii.zero, byte <= Ascii.nine, digitCount < maximumDigits else { return nil }
            mantissa = mantissa * 10 + Int(byte - Ascii.zero)
            digitCount += 1
        }
    }
    let decimals = digitCount - (digitsBeforeDot ?? digitCount)
    guard digitCount > 0, digitsBeforeDot == nil || decimals > 0 else { return nil }
    let magnitude = decimals == 0 ? Double(mantissa) : Double(mantissa) / powersOfTen[decimals]
    return isNegative ? -magnitude : magnitude
}
