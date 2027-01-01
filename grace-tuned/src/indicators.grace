//! The six indicators, each written over a whole symbol into a reused array.
//!
//! Entries before an indicator's first valid index are left untouched.
//!
//! `--release` fuses `x + a * b` into one rounding but leaves `x - a * b`
//! alone. The sums here are written `x - (-a) * b`: the same bits as the sum
//! with two roundings, without hiding the product from the optimizer. The test
//! on slopes fails if a later compiler fuses subtractions too.
//!
//! `@hot` matters: without it the calls to `std.math` and to the small
//! functions below stay calls, one or more per bar.

use std.math
use std.simd.{f64x4}
use rounding.{rounded}

/// Bars whose slopes are computed together.
const LANES: i64 = 16

/// `value + alpha * (close - value)`.
@inline
fn ema_step(value: f64, close: f64, alpha: f64) -> f64 {
    value - alpha * (value - close)
}

@inline
fn ema_alpha(n: i64) -> f64 {
    2.0 / ((n + 1) as f64)
}

/// Exponential moving average of `close`, seeded with the mean of `n` closes,
/// up to bar `stop` excluded. Returns the last value.
@hot
fn ema(mut out: Vec[f64], close: Vec[f64], n: i64, stop: i64) -> f64
    requires n >= 1 && n <= stop && stop <= close.len() && close.len() <= out.len()
{
    var sum: f64 = 0.0
    for i in 0..n { sum = sum + close[i] }
    var value = sum / (n as f64)
    out[n - 1] = value
    for i in n..stop {
        value = ema_step(value, close[i], ema_alpha(n))
        out[i] = value
    }
    value
}

// SPEC.md 2.1: float min and max are written as comparisons. On a tie or a NaN
// the second value is kept, as in `../grace/`.
@inline
fn higher(a: f64, b: f64) -> f64 {
    if a > b { a } else { b }
}

@inline
fn lower(a: f64, b: f64) -> f64 {
    if a < b { a } else { b }
}

@inline
fn gain(change: f64) -> f64 {
    if change > 0.0 { change } else { 0.0 }
}

@inline
fn loss(change: f64) -> f64 {
    if change < 0.0 { -change } else { 0.0 }
}

/// Largest of the bar's range and its two gaps from the previous close.
@inline
fn true_range(high: f64, low: f64, previous_close: f64) -> f64 {
    let range = higher(math.fabs(high - previous_close), high - low)
    higher(math.fabs(low - previous_close), range)
}

/// One bar of a Wilder average; `keep` is the negated `length - 1`.
@inline
fn wilder_step(value: f64, term: f64, keep: f64, length: f64) -> f64 {
    (term - value * keep) / length
}

/// Wilder average true range over `n` bars, up to bar `stop` excluded.
/// Returns the last value.
@hot
fn atr(mut out: Vec[f64], high: Vec[f64], low: Vec[f64], close: Vec[f64], n: i64, stop: i64) -> f64
    requires n >= 1 && n < stop && stop <= close.len() && close.len() <= out.len()
        && high.len() == close.len() && low.len() == close.len()
{
    var sum: f64 = 0.0
    for i in 1..n + 1 { sum = sum + true_range(high[i], low[i], close[i - 1]) }
    var value = sum / (n as f64)
    out[n] = value
    for i in n + 1..stop {
        let range = true_range(high[i], low[i], close[i - 1])
        value = wilder_step(value, range, (1 - n) as f64, n as f64)
        out[i] = value
    }
    value
}

@inline
fn rsi_value(average_gain: f64, average_loss: f64) -> f64 {
    if average_loss == 0.0 {
        return if average_gain == 0.0 { 50.0 } else { 100.0 }
    }
    let rs = average_gain / average_loss
    100.0 - 100.0 / (1.0 + rs)
}

/// Wilder relative strength index of `close` over `n` changes, up to bar
/// `stop` excluded. Returns the last average gain and average loss.
@hot
fn rsi(mut out: Vec[f64], close: Vec[f64], n: i64, stop: i64) -> (f64, f64)
    requires n >= 1 && n < stop && stop <= close.len() && close.len() <= out.len()
{
    var gains: f64 = 0.0
    var losses: f64 = 0.0
    for i in 1..n + 1 {
        let change = close[i] - close[i - 1]
        gains = gains + gain(change)
        losses = losses + loss(change)
    }
    var average_gain = gains / (n as f64)
    var average_loss = losses / (n as f64)
    out[n] = rsi_value(average_gain, average_loss)
    for i in n + 1..stop {
        let change = close[i] - close[i - 1]
        average_gain = wilder_step(average_gain, gain(change), (1 - n) as f64, n as f64)
        average_loss = wilder_step(average_loss, loss(change), (1 - n) as f64, n as f64)
        out[i] = rsi_value(average_gain, average_loss)
    }
    (average_gain, average_loss)
}

/// Periods of the recursive indicators.
pub struct Periods {
    pub fast: i64,
    pub slow: i64,
    pub atr: i64,
    pub rsi: i64,
}

/// Both moving averages, the average true range and the strength index.
///
/// Each one waits on its own previous bar, so they share one pass over the
/// bars: the processor runs the four chains side by side.
@hot
pub fn recursive(
    mut fast: Vec[f64], mut slow: Vec[f64], mut range: Vec[f64], mut strength: Vec[f64],
    high: Vec[f64], low: Vec[f64], close: Vec[f64], p: Periods, start: i64
)
{
    var fast_value = ema(mut fast, close, p.fast, start)
    var slow_value = ema(mut slow, close, p.slow, start)
    var range_value = atr(mut range, high, low, close, p.atr, start)
    let averages = rsi(mut strength, close, p.rsi, start)
    var average_gain = averages.0
    var average_loss = averages.1
    let fast_alpha = ema_alpha(p.fast)
    let slow_alpha = ema_alpha(p.slow)
    let atr_length = p.atr as f64
    let atr_keep = (1 - p.atr) as f64
    let rsi_length = p.rsi as f64
    let rsi_keep = (1 - p.rsi) as f64
    // Stated after the calls, which make the prover forget the lengths: with it
    // no index of the loop needs a check.
    assert start >= 1 && high.len() == close.len() && low.len() == close.len()
        && close.len() <= fast.len() && close.len() <= slow.len()
        && close.len() <= range.len() && close.len() <= strength.len()
    for i in start..close.len() {
        let now = close[i]
        let before = close[i - 1]
        fast_value = ema_step(fast_value, now, fast_alpha)
        fast[i] = fast_value
        slow_value = ema_step(slow_value, now, slow_alpha)
        slow[i] = slow_value
        // `true_range` written out: calls inside an inlined call stay calls.
        let up = higher(math.fabs(high[i] - before), high[i] - low[i])
        let true_high = higher(math.fabs(low[i] - before), up)
        range_value = wilder_step(range_value, true_high, atr_keep, atr_length)
        range[i] = range_value
        let change = now - before
        average_gain = wilder_step(average_gain, gain(change), rsi_keep, rsi_length)
        average_loss = wilder_step(average_loss, loss(change), rsi_keep, rsi_length)
        strength[i] = rsi_value(average_gain, average_loss)
    }
}

/// Regression slope over `n` closes, in basis points of the close per bar.
/// Each bar sums its whole window, oldest first; `LANES` bars go together.
@hot
pub fn slope(mut out: Vec[f64], close: Vec[f64], n: i64)
    requires n >= 2 && n <= close.len() && close.len() <= out.len()
{
    let half = ((n - 1) as f64) / 2.0
    var weights: Vec[f64] = Vec.with_capacity(n) // negated: see the top of the file
    for j in 0..n { weights.push(half - (j as f64)) }
    let sxx = ((n * (n * n - 1)) as f64) / 12.0
    let sxx4 = f64x4.splat(sxx)
    let bps = f64x4.splat(10000.0)
    var i = n - 1
    while i <= close.len() - LANES {
        let first = i - n + 1
        var a = f64x4.zero()
        var b = f64x4.zero()
        var c = f64x4.zero()
        var d = f64x4.zero()
        for j in first..i + 1 {
            let w = f64x4.splat(weights[j - first])
            a = a - w * f64x4.load_vec(close, j)
            b = b - w * f64x4.load_vec(close, j + 4)
            c = c - w * f64x4.load_vec(close, j + 8)
            d = d - w * f64x4.load_vec(close, j + 12)
        }
        (a / sxx4 / f64x4.load_vec(close, i) * bps).store_vec(mut out, i)
        (b / sxx4 / f64x4.load_vec(close, i + 4) * bps).store_vec(mut out, i + 4)
        (c / sxx4 / f64x4.load_vec(close, i + 8) * bps).store_vec(mut out, i + 8)
        (d / sxx4 / f64x4.load_vec(close, i + 12) * bps).store_vec(mut out, i + 12)
        i += LANES
    }
    for k in i..close.len() {
        let first = k - n + 1
        var sum: f64 = 0.0
        for j in first..k + 1 { sum = sum - weights[j - first] * close[j] }
        out[k] = sum / sxx / close[k] * 10000.0
    }
}

/// Highest high and lowest low of the `n` bars before each bar.
/// Each bar scans its whole window; eight bars go together.
@hot
pub fn channel(mut top: Vec[f64], mut bottom: Vec[f64], high: Vec[f64], low: Vec[f64], n: i64)
    requires n >= 1 && n <= high.len() && low.len() == high.len()
        && high.len() <= top.len() && high.len() <= bottom.len()
{
    var i = n
    while i <= high.len() - 8 {
        let first = i - n
        var top_a = f64x4.load_vec(high, first)
        var top_b = f64x4.load_vec(high, first + 4)
        var bottom_a = f64x4.load_vec(low, first)
        var bottom_b = f64x4.load_vec(low, first + 4)
        for j in first + 1..i {
            let next_top_a = f64x4.load_vec(high, j)
            top_a = next_top_a.gt(top_a).select(next_top_a, top_a)
            let next_top_b = f64x4.load_vec(high, j + 4)
            top_b = next_top_b.gt(top_b).select(next_top_b, top_b)
            let next_bottom_a = f64x4.load_vec(low, j)
            bottom_a = next_bottom_a.lt(bottom_a).select(next_bottom_a, bottom_a)
            let next_bottom_b = f64x4.load_vec(low, j + 4)
            bottom_b = next_bottom_b.lt(bottom_b).select(next_bottom_b, bottom_b)
        }
        top_a.store_vec(mut top, i)
        top_b.store_vec(mut top, i + 4)
        bottom_a.store_vec(mut bottom, i)
        bottom_b.store_vec(mut bottom, i + 4)
        i += 8
    }
    for k in i..high.len() {
        var highest = high[k - n]
        var lowest = low[k - n]
        for j in k - n + 1..k {
            highest = higher(high[j], highest)
            lowest = lower(low[j], lowest)
        }
        top[k] = highest
        bottom[k] = lowest
    }
}

test "ema seeds with the mean then follows alpha" {
    var out: Vec[f64] = Vec.zeroed(4)
    let last = ema(mut out, [1.0, 2.0, 3.0, 6.0], 3, 4)
    assert out[2] == 2.0 && out[3] == 4.0 && last == 4.0
}

test "atr takes the largest of range and gaps" {
    var out: Vec[f64] = Vec.zeroed(4)
    let last = atr(mut out, [10.0, 12.0, 20.0, 9.0], [9.0, 11.0, 19.0, 8.0], [9.5, 11.5, 19.5, 8.5], 2, 4)
    // True ranges: 2.5, 8.5, 11.5.
    assert out[2] == 5.5 && out[3] == 8.5 && last == 8.5
}

test "rsi covers flat, rising and mixed windows" {
    var out: Vec[f64] = Vec.zeroed(4)
    let flat = rsi(mut out, [5.0, 5.0, 5.0, 5.0], 2, 4)
    assert out[2] == 50.0 && out[3] == 50.0 && flat.0 == 0.0
    let mixed = rsi(mut out, [1.0, 2.0, 3.0, 2.0], 2, 4)
    assert out[2] == 100.0 && out[3] == 50.0 && mixed.1 == 0.5
}

test "slope of a straight line" {
    var out: Vec[f64] = Vec.zeroed(4)
    slope(mut out, [1.0, 2.0, 3.0, 4.0], 3)
    assert out[2] == 1.0 / 3.0 * 10000.0 && out[3] == 2500.0
}

test "slope rounds each product on its own, in the blocks and in the tail" {
    var close: Vec[f64] = Vec.new()
    for j in 0..60 { close.push(78151.78 - (j as f64) * -0.37) }
    var out: Vec[f64] = Vec.zeroed(60)
    slope(mut out, close, 40)
    // Bits of the unfused result; fused products give another value.
    assert math.f64_to_bits(out[39]) == 4586982517979809024
    for i in 39..60 {
        var sum: f64 = 0.0
        for j in 0..40 { sum = sum + rounded(((j as f64) - 19.5) * close[i - 39 + j]) }
        assert out[i] == sum / 5330.0 / close[i] * 10000.0
    }
}

test "channel leaves the current bar out" {
    var top: Vec[f64] = Vec.zeroed(4)
    var bottom: Vec[f64] = Vec.zeroed(4)
    channel(mut top, mut bottom, [3.0, 5.0, 4.0, 9.0], [2.0, 1.0, 3.0, 0.0], 2)
    assert top[2] == 5.0 && bottom[2] == 1.0
    assert top[3] == 5.0 && bottom[3] == 1.0
}

test "channel gives the same values in the blocks and in the tail" {
    var high: Vec[f64] = Vec.new()
    var low: Vec[f64] = Vec.new()
    for j in 0..30 {
        high.push(((j * 37 % 31) as f64) + 50.0)
        low.push((j * 23 % 29) as f64)
    }
    var top: Vec[f64] = Vec.zeroed(30)
    var bottom: Vec[f64] = Vec.zeroed(30)
    channel(mut top, mut bottom, high, low, 5)
    for i in 5..30 {
        var highest = high[i - 5]
        var lowest = low[i - 5]
        for j in i - 4..i {
            if high[j] > highest { highest = high[j] }
            if low[j] < lowest { lowest = low[j] }
        }
        assert top[i] == highest && bottom[i] == lowest
    }
}
