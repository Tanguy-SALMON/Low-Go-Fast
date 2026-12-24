//! The indicators (SPEC section 4). Each function fills `out` (one value per bar) from its first valid index on; the
//! entries before are left as they were and must not be read. A series too short to have a valid index is left untouched.
//!
//! Every formula is written one operation at a time, in the order of the specification: the last bits depend on it.

const std = @import("std");
const assert = std.debug.assert;
const testing = std.testing;

/// Period of the ATR.
pub const atr_period = 14;

/// Longest regression window that `slope` accepts.
pub const max_slope_len = 64;

/// Exponential moving average, seeded with the mean of the first `period` closes. First valid index: `period - 1`.
pub fn ema(out: []f64, closes: []const f64, period: u32) void {
    assert(out.len == closes.len and period > 0);
    if (closes.len < period) return;

    var sum: f64 = 0.0;
    for (closes[0..period]) |close| sum = sum + close;
    var average = sum / toFloat(period);
    out[period - 1] = average;

    const alpha = 2.0 / toFloat(period + 1);
    for (out[period..], closes[period..]) |*value, close| {
        const difference = close - average;
        const move = alpha * difference;
        average = average + move;
        value.* = average;
    }
}

/// Wilder average true range over `atr_period` bars. First valid index: `atr_period`.
pub fn atr(out: []f64, highs: []const f64, lows: []const f64, closes: []const f64) void {
    assert(out.len == closes.len and highs.len == closes.len and lows.len == closes.len);
    if (closes.len <= atr_period) return;

    var sum: f64 = 0.0;
    for (1..atr_period + 1) |i| sum = sum + trueRange(highs[i], lows[i], closes[i - 1]);
    var average = sum / @as(f64, atr_period);
    out[atr_period] = average;

    for (atr_period + 1..closes.len) |i| {
        const weighted = average * @as(f64, atr_period - 1);
        const total = weighted + trueRange(highs[i], lows[i], closes[i - 1]);
        average = total / @as(f64, atr_period);
        out[i] = average;
    }
}

/// Largest of the bar's range and its two distances to the previous close.
fn trueRange(high: f64, low: f64, previous_close: f64) f64 {
    const range = high - low;
    const above = @abs(high - previous_close);
    const below = @abs(low - previous_close);
    var largest = range;
    if (above > largest) largest = above;
    if (below > largest) largest = below;
    return largest;
}

/// Wilder relative strength index of the closes. First valid index: `period`.
pub fn rsi(out: []f64, closes: []const f64, period: u32) void {
    assert(out.len == closes.len and period > 0);
    if (closes.len <= period) return;

    const divisor = toFloat(period);
    const weight = toFloat(period - 1);

    var gain_sum: f64 = 0.0;
    var loss_sum: f64 = 0.0;
    for (1..period + 1) |i| {
        const change = closes[i] - closes[i - 1];
        gain_sum = gain_sum + gainOf(change);
        loss_sum = loss_sum + lossOf(change);
    }
    var average_gain = gain_sum / divisor;
    var average_loss = loss_sum / divisor;
    out[period] = rsiValue(average_gain, average_loss);

    for (period + 1..closes.len) |i| {
        const change = closes[i] - closes[i - 1];
        const weighted_gain = average_gain * weight;
        const total_gain = weighted_gain + gainOf(change);
        average_gain = total_gain / divisor;
        const weighted_loss = average_loss * weight;
        const total_loss = weighted_loss + lossOf(change);
        average_loss = total_loss / divisor;
        out[i] = rsiValue(average_gain, average_loss);
    }
}

fn gainOf(change: f64) f64 {
    return if (change > 0.0) change else 0.0;
}

fn lossOf(change: f64) f64 {
    return if (change < 0.0) -change else 0.0;
}

/// RSI from the average gain and loss: 50 without any move, 100 without any loss.
fn rsiValue(average_gain: f64, average_loss: f64) f64 {
    if (average_loss == 0.0) return if (average_gain == 0.0) 50.0 else 100.0;
    const strength = average_gain / average_loss;
    const denominator = 1.0 + strength;
    const fraction = 100.0 / denominator;
    return 100.0 - fraction;
}

/// Linear-regression slope of the last `len` closes, in bps of the close per bar. First valid index: `len - 1`.
/// Computed directly over the window for every bar, as the specification requires.
pub fn slope(out: []f64, closes: []const f64, len: u32) void {
    assert(out.len == closes.len and len > 1 and len <= max_slope_len);
    if (closes.len < len) return;

    var weight_buffer: [max_slope_len]f64 = undefined;
    const weights = weight_buffer[0..len];
    const half = toFloat(len - 1) / 2.0;
    for (weights, 0..) |*weight, j| weight.* = toFloat(@intCast(j)) - half;
    const sxx = toFloat(len * (len * len - 1)) / 12.0;

    for (len - 1..closes.len) |i| {
        var sum: f64 = 0.0;
        for (weights, closes[i + 1 - len ..][0..len]) |weight, close| {
            const product = weight * close;
            sum = sum + product;
        }
        const per_bar = sum / sxx;
        const relative = per_bar / closes[i];
        out[i] = relative * 10000.0;
    }
}

/// Highest high and lowest low of the `lookback` bars before each bar. First valid index: `lookback`.
/// Scans the whole window for every bar, as the specification requires.
pub fn channel(
    out_highest: []f64,
    out_lowest: []f64,
    highs: []const f64,
    lows: []const f64,
    lookback: u32,
) void {
    assert(out_highest.len == highs.len and out_lowest.len == highs.len and lows.len == highs.len);
    assert(lookback > 0);
    if (highs.len <= lookback) return;

    for (lookback..highs.len) |i| {
        const start = i - lookback;
        var highest = highs[start];
        var lowest = lows[start];
        for (highs[start..i], lows[start..i]) |high, low| {
            if (high > highest) highest = high;
            if (low < lowest) lowest = low;
        }
        out_highest[i] = highest;
        out_lowest[i] = lowest;
    }
}

fn toFloat(integer: u32) f64 {
    return @floatFromInt(integer);
}

test ema {
    var out: [5]f64 = undefined;
    ema(&out, &.{ 1, 2, 3, 5, 5 }, 3);
    try testing.expectEqualSlices(f64, &.{ 2, 3.5, 4.25 }, out[2..]);
}

test trueRange {
    try testing.expectEqual(2, trueRange(11, 9, 10));
    try testing.expectEqual(4, trueRange(14, 13, 10));
    try testing.expectEqual(5, trueRange(6, 5, 10));
}

test atr {
    // Constant range of 2 around an unchanged close, then one bar with a range of 16.
    var highs: [17]f64 = @splat(11);
    var lows: [17]f64 = @splat(9);
    const closes: [17]f64 = @splat(10);
    highs[16] = 18;
    lows[16] = 2;
    var out: [17]f64 = undefined;
    atr(&out, &highs, &lows, &closes);
    try testing.expectEqualSlices(f64, &.{ 2, 2, 3 }, out[14..]);
}

test rsi {
    var out: [5]f64 = undefined;
    rsi(&out, &.{ 10, 11, 10, 10, 12 }, 2);
    // Averages of gain and loss: 0.5 and 0.5, then 0.25 and 0.25, then 1.125 and 0.125.
    try testing.expectEqualSlices(f64, &.{ 50, 50, 90 }, out[2..]);
}

test "rsi without losses or moves" {
    var out: [3]f64 = undefined;
    rsi(&out, &.{ 1, 2, 3 }, 2);
    try testing.expectEqual(100, out[2]);
    rsi(&out, &.{ 3, 3, 3 }, 2);
    try testing.expectEqual(50, out[2]);
}

test slope {
    var out: [4]f64 = undefined;
    slope(&out, &.{ 2, 4, 6, 8 }, 3);
    // The slope is 2 per bar.
    try testing.expectEqual(@as(f64, 2.0) / 6.0 * 10000.0, out[2]);
    try testing.expectEqual(2500, out[3]);
}

test channel {
    var highest: [5]f64 = undefined;
    var lowest: [5]f64 = undefined;
    channel(&highest, &lowest, &.{ 5, 7, 6, 9, 1 }, &.{ 4, 3, 5, 8, 0 }, 2);
    try testing.expectEqualSlices(f64, &.{ 7, 7, 9 }, highest[2..]);
    try testing.expectEqualSlices(f64, &.{ 3, 3, 5 }, lowest[2..]);
}

test "series shorter than the period are left untouched" {
    const prices = [_]f64{ 1, 2 };
    var out: [2]f64 = @splat(-1);
    var other: [2]f64 = @splat(-1);
    ema(&out, &prices, 3);
    atr(&out, &prices, &prices, &prices);
    rsi(&out, &prices, 2);
    slope(&out, &prices, 3);
    channel(&out, &other, &prices, &prices, 2);
    try testing.expectEqualSlices(f64, &.{ -1, -1 }, &out);
    try testing.expectEqualSlices(f64, &.{ -1, -1 }, &other);
}
