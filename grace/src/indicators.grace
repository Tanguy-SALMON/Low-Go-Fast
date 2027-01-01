//! The six indicators, each written over a whole symbol into a reused array.
//!
//! Entries before an indicator's first valid index are left untouched.

use std.hint
use std.math
use rounding.{rounded}

/// Exponential moving average of `close`, seeded with the mean of `n` closes.
pub fn ema(mut out: Vec[f64], close: Vec[f64], n: i64)
    requires n >= 1 && n <= close.len() && close.len() <= out.len()
{
    var sum: f64 = 0.0
    for i in 0..n { sum = sum + close[i] }
    var value = sum / (n as f64)
    out[n - 1] = value
    let alpha = 2.0 / ((n + 1) as f64)
    for i in n..close.len() {
        let d = close[i] - value
        value = value + rounded(alpha * d)
        out[i] = value
    }
}

/// Largest of the bar's range and its two gaps from the previous close.
@inline
fn true_range(high: f64, low: f64, previous_close: f64) -> f64 {
    let range = high - low
    let up = abs(high - previous_close)
    let down = abs(low - previous_close)
    let larger = if up > range { up } else { range }
    if down > larger { down } else { larger }
}

@inline
fn abs(x: f64) -> f64 {
    if x < 0.0 { -x } else { x }
}

/// Wilder average true range over `n` bars.
pub fn atr(mut out: Vec[f64], high: Vec[f64], low: Vec[f64], close: Vec[f64], n: i64)
    requires n >= 1 && n < close.len() && close.len() <= out.len()
        && high.len() == close.len() && low.len() == close.len()
{
    let length = n as f64
    let keep = (n - 1) as f64
    var sum: f64 = 0.0
    for i in 1..n + 1 { sum = sum + true_range(high[i], low[i], close[i - 1]) }
    var value = sum / length
    out[n] = value
    for i in n + 1..close.len() {
        let q = rounded(value * keep) + true_range(high[i], low[i], close[i - 1])
        value = q / length
        out[i] = value
    }
}

@inline
fn gain(change: f64) -> f64 {
    if change > 0.0 { change } else { 0.0 }
}

@inline
fn loss(change: f64) -> f64 {
    if change < 0.0 { -change } else { 0.0 }
}

@inline
fn rsi_value(average_gain: f64, average_loss: f64) -> f64 {
    if average_loss == 0.0 {
        return if average_gain == 0.0 { 50.0 } else { 100.0 }
    }
    let rs = average_gain / average_loss
    100.0 - 100.0 / (1.0 + rs)
}

/// Wilder relative strength index of `close` over `n` changes.
pub fn rsi(mut out: Vec[f64], close: Vec[f64], n: i64)
    requires n >= 1 && n < close.len() && close.len() <= out.len()
{
    let length = n as f64
    let keep = (n - 1) as f64
    var gains: f64 = 0.0
    var losses: f64 = 0.0
    for i in 1..n + 1 {
        let change = close[i] - close[i - 1]
        gains = gains + gain(change)
        losses = losses + loss(change)
    }
    var average_gain = gains / length
    var average_loss = losses / length
    out[n] = rsi_value(average_gain, average_loss)
    for i in n + 1..close.len() {
        let change = close[i] - close[i - 1]
        average_gain = (rounded(average_gain * keep) + gain(change)) / length
        average_loss = (rounded(average_loss * keep) + loss(change)) / length
        out[i] = rsi_value(average_gain, average_loss)
    }
}

/// Regression slope over `n` closes, in basis points of the close per bar.
/// Each bar sums its whole window, oldest first.
pub fn slope(mut out: Vec[f64], close: Vec[f64], n: i64)
    requires n >= 2 && n <= close.len() && close.len() <= out.len()
{
    let half = ((n - 1) as f64) / 2.0
    var weights: Vec[f64] = Vec.with_capacity(n)
    for j in 0..n { weights.push((j as f64) - half) }
    let sxx = ((n * (n * n - 1)) as f64) / 12.0
    for i in n - 1..close.len() {
        let base = i - n + 1
        var sum: f64 = 0.0
        for j in 0..weights.len() {
            // `rounded` written out: 0.5.6 leaves the call in this hottest loop.
            let product = (weights[j] * close[base + j]).bitcast[i64]()
            sum = sum + hint.black_box(product).bitcast[f64]()
        }
        out[i] = sum / sxx / close[i] * 10000.0
    }
}

/// Highest high and lowest low of the `n` bars before each bar.
/// Each bar scans its whole window.
pub fn channel(mut top: Vec[f64], mut bottom: Vec[f64], high: Vec[f64], low: Vec[f64], n: i64)
    requires n >= 1 && n <= high.len() && low.len() == high.len()
        && high.len() <= top.len() && high.len() <= bottom.len()
{
    for i in n..high.len() {
        var highest = high[i - n]
        var lowest = low[i - n]
        for j in i - n + 1..i {
            if high[j] > highest { highest = high[j] }
            if low[j] < lowest { lowest = low[j] }
        }
        top[i] = highest
        bottom[i] = lowest
    }
}

test "ema seeds with the mean then follows alpha" {
    var out: Vec[f64] = Vec.zeroed(4)
    ema(mut out, [1.0, 2.0, 3.0, 6.0], 3)
    assert out[2] == 2.0 && out[3] == 4.0
}

test "atr takes the largest of range and gaps" {
    var out: Vec[f64] = Vec.zeroed(4)
    atr(mut out, [10.0, 12.0, 20.0, 9.0], [9.0, 11.0, 19.0, 8.0], [9.5, 11.5, 19.5, 8.5], 2)
    // True ranges: 2.5, 8.5, 11.5.
    assert out[2] == 5.5 && out[3] == 8.5
}

test "rsi covers flat, rising and mixed windows" {
    var out: Vec[f64] = Vec.zeroed(4)
    rsi(mut out, [5.0, 5.0, 5.0, 5.0], 2)
    assert out[2] == 50.0 && out[3] == 50.0
    rsi(mut out, [1.0, 2.0, 3.0, 2.0], 2)
    assert out[2] == 100.0 && out[3] == 50.0
}

test "slope of a straight line" {
    var out: Vec[f64] = Vec.zeroed(4)
    slope(mut out, [1.0, 2.0, 3.0, 4.0], 3)
    assert out[2] == 1.0 / 3.0 * 10000.0 && out[3] == 2500.0
}

test "slope rounds each product on its own" {
    var close: Vec[f64] = Vec.new()
    for j in 0..40 { close.push(78151.78 + rounded((j as f64) * 0.37)) }
    var out: Vec[f64] = Vec.zeroed(40)
    slope(mut out, close, 40)
    // Bits of the unfused result; fused products give another value.
    assert math.f64_to_bits(out[39]) == 4586982517979809024
}

test "channel leaves the current bar out" {
    var top: Vec[f64] = Vec.zeroed(4)
    var bottom: Vec[f64] = Vec.zeroed(4)
    channel(mut top, mut bottom, [3.0, 5.0, 4.0, 9.0], [2.0, 1.0, 3.0, 0.0], 2)
    assert top[2] == 5.0 && bottom[2] == 1.0
    assert top[3] == 5.0 && bottom[3] == 1.0
}
