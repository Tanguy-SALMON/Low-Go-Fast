//! Exact conversions between decimal text and numbers (SPEC sections 3 and 8.4).

const std = @import("std");
const Io = std.Io;
const testing = std.testing;

/// Most digits after the dot that a price may have.
const max_fraction_digits = 15;

/// Prices have at most 15 significant digits, so their digits read as an integer stay below this limit.
const mantissa_limit = 1_000_000_000_000_000;

/// Powers of ten that are exact in f64.
const powers_of_ten = [max_fraction_digits + 1]f64{
    1e0, 1e1, 1e2,  1e3,  1e4,  1e5,  1e6,  1e7,
    1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15,
};

pub const ParseError = error{
    /// The text is not a number of the expected form.
    InvalidNumber,
    /// The number has too many digits to be converted exactly.
    NumberOutOfRange,
};

/// Parses `[-]digits`. Stricter than `std.fmt.parseInt`, which also takes `+` and `_`.
pub fn parseInteger(comptime T: type, text: []const u8) ParseError!T {
    const digits = if (std.mem.startsWith(u8, text, "-")) text[1..] else text;
    if (digits.len == 0) return error.InvalidNumber;
    for (digits) |char| {
        if (!std.ascii.isDigit(char)) return error.InvalidNumber;
    }
    return std.fmt.parseInt(T, text, 10) catch |err| switch (err) {
        error.Overflow => error.NumberOutOfRange,
        error.InvalidCharacter => error.InvalidNumber,
    };
}

/// Parses `[-]digits[.digits]` to the nearest f64: both the digits and the power of ten are exact in f64, so the single
/// division is the only rounding.
pub fn parsePrice(text: []const u8) ParseError!f64 {
    const negative = std.mem.startsWith(u8, text, "-");
    const unsigned = if (negative) text[1..] else text;

    var mantissa: u64 = 0;
    var digits: usize = 0;
    var dot: ?usize = null;
    for (unsigned, 0..) |char, i| switch (char) {
        '0'...'9' => {
            mantissa = mantissa * 10 + (char - '0');
            if (mantissa >= mantissa_limit) return error.NumberOutOfRange;
            digits += 1;
        },
        '.' => {
            if (dot != null or i == 0) return error.InvalidNumber;
            dot = i;
        },
        else => return error.InvalidNumber,
    };
    if (digits == 0) return error.InvalidNumber;

    var value: f64 = @floatFromInt(mantissa);
    if (dot) |position| {
        const fraction_digits = unsigned.len - position - 1;
        if (fraction_digits == 0) return error.InvalidNumber;
        if (fraction_digits > max_fraction_digits) return error.NumberOutOfRange;
        value = value / powers_of_ten[fraction_digits];
    }
    return if (negative) -value else value;
}

pub const WriteError = Io.Writer.Error || error{
    /// The value is infinite, not a number, or too large for the 128-bit arithmetic (2^107 and up).
    UnsupportedValue,
};

/// Writes `value` with 6 decimals, rounded once, half to even, on its exact binary value.
/// `std.fmt` is not used for this: it rounds the shortest decimal form, which is a second rounding.
pub fn writeFixed6(writer: *Io.Writer, value: f64) WriteError!void {
    const micros = try roundToMicros(@abs(value));
    const sign = if (std.math.signbit(value)) "-" else "";
    try writer.print("{s}{d}.{d:0>6}", .{ sign, micros / 1_000_000, micros % 1_000_000 });
}

/// Returns `magnitude * 10^6` rounded half to even, computed with integers only.
fn roundToMicros(magnitude: f64) error{UnsupportedValue}!u128 {
    if (!std.math.isFinite(magnitude)) return error.UnsupportedValue;

    // magnitude = significand * 2^exponent, exactly.
    const bits: u64 = @bitCast(magnitude);
    const fraction = bits & ((1 << 52) - 1);
    const biased_exponent: i32 = @intCast(bits >> 52);
    const significand = if (biased_exponent == 0) fraction else fraction | (1 << 52);
    // Subnormal numbers share the exponent of the smallest normal ones. The type is needed: `@max` would infer u31.
    const normal_exponent: i32 = @max(biased_exponent, 1);
    const exponent = normal_exponent - 1075;

    // 10^6 = 15625 * 2^6, so magnitude * 10^6 = product * 2^shift, with product < 2^67.
    const product = @as(u128, significand) * 15625;
    const shift = exponent + 6;
    if (shift > 60) return error.UnsupportedValue;
    if (shift >= 0) return product << @intCast(shift);
    if (shift < -68) return 0; // Less than half of the last decimal.

    const dropped_bits: u7 = @intCast(-shift);
    const quotient = product >> dropped_bits;
    const remainder = product - (quotient << dropped_bits);
    const half = @as(u128, 1) << (dropped_bits - 1);
    const round_up = remainder > half or (remainder == half and quotient % 2 == 1);
    return quotient + @intFromBool(round_up);
}

test parseInteger {
    try testing.expectEqual(1793796180, try parseInteger(i64, "1793796180"));
    try testing.expectEqual(-5, try parseInteger(i64, "-5"));
    for ([_][]const u8{ "", "-", "+1", "1_0", " 1", "1.0", "a" }) |text| {
        try testing.expectError(error.InvalidNumber, parseInteger(i64, text));
    }
    try testing.expectError(error.NumberOutOfRange, parseInteger(u32, "4294967296"));
    try testing.expectError(error.NumberOutOfRange, parseInteger(u32, "-1"));
}

test parsePrice {
    try testing.expectEqual(0.1902, try parsePrice("0.1902"));
    try testing.expectEqual(78151.78, try parsePrice("78151.78"));
    try testing.expectEqual(-12.5, try parsePrice("-12.5"));
    try testing.expectEqual(700, try parsePrice("700"));
    try testing.expectEqual(123456789.012345, try parsePrice("123456789.012345"));
    try testing.expectEqual(1e-15, try parsePrice("0.000000000000001"));
}

test "parsePrice rejects malformed text" {
    for ([_][]const u8{ "", "-", ".", ".5", "5.", "1.2.3", "+1", "--1", "1e5", "1 ", "nan", "1,2" }) |text| {
        try testing.expectError(error.InvalidNumber, parsePrice(text));
    }
    try testing.expectError(error.NumberOutOfRange, parsePrice("1234567890.123456"));
    try testing.expectError(error.NumberOutOfRange, parsePrice("0.0000000000000001"));
}

test writeFixed6 {
    const cases = [_]struct { f64, []const u8 }{
        .{ 0.0078125, "0.007812" },
        .{ -0.0078125, "-0.007812" },
        .{ 2.5e-7, "0.000000" },
        .{ -2.5e-7, "-0.000000" },
        .{ 5e-7, "0.000000" },
        .{ 1.5e-6, "0.000002" },
        .{ 123.4567885, "123.456789" },
        .{ 0.0, "0.000000" },
        .{ -0.0, "-0.000000" },
        .{ 1.0 / 3.0, "0.333333" },
        .{ 0.0234375, "0.023438" }, // A tie whose even neighbour is above.
        .{ 0.9999999, "1.000000" },
        .{ std.math.floatTrueMin(f64), "0.000000" },
        .{ -9375.958958, "-9375.958958" },
        .{ 1e22, "10000000000000000000000.000000" },
    };
    for (cases) |case| {
        const value, const expected = case;
        var buffer: [64]u8 = undefined;
        var writer: Io.Writer = .fixed(&buffer);
        try writeFixed6(&writer, value);
        try testing.expectEqualStrings(expected, writer.buffered());
    }
}

test "writeFixed6 rejects values it cannot represent" {
    var buffer: [64]u8 = undefined;
    var writer: Io.Writer = .fixed(&buffer);
    for ([_]f64{ std.math.inf(f64), std.math.nan(f64), 1e300 }) |value| {
        try testing.expectError(error.UnsupportedValue, writeFixed6(&writer, value));
    }
}
