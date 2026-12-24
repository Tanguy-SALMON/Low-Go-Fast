//! Technical indicators (SPEC section 4).
//!
//! Each function fills `out`, which has one entry per bar. Entries before the first valid index are left untouched
//! and must not be read; when there are too few bars nothing is written. Periods must be at least 1.

use crate::candles::Candles;
use crate::grid::Setting;

/// Period of the Wilder ATR.
pub const ATR_PERIOD: u32 = 14;

/// Indicator arrays of one unit. A worker reuses the same buffers from unit to unit, the values are always recomputed.
#[derive(Debug, Default)]
pub struct Indicators {
    /// EMA of the closes, fast period.
    pub ema_fast: Vec<f64>,
    /// EMA of the closes, slow period.
    pub ema_slow: Vec<f64>,
    /// Wilder average true range.
    pub atr: Vec<f64>,
    /// Wilder relative strength index.
    pub rsi: Vec<f64>,
    /// Regression slope, in bps of the close per bar.
    pub slope: Vec<f64>,
    /// Highest high of the previous bars.
    pub highest: Vec<f64>,
    /// Lowest low of the previous bars.
    pub lowest: Vec<f64>,
}

impl Indicators {
    /// Recomputes every indicator of `setting` from the candles.
    pub fn compute(&mut self, candles: &Candles, setting: &Setting) {
        self.resize(candles.len());
        let close = &candles.close;
        ema(close, setting.fast, &mut self.ema_fast);
        ema(close, setting.slow, &mut self.ema_slow);
        atr(candles, &mut self.atr);
        rsi(close, setting.rsi_n, &mut self.rsi);
        slope(close, setting.slope_len, &mut self.slope);
        channel(candles, setting.brk, &mut self.highest, &mut self.lowest);
    }

    /// Gives every array one entry per bar.
    fn resize(&mut self, bars: usize) {
        for values in [
            &mut self.ema_fast,
            &mut self.ema_slow,
            &mut self.atr,
            &mut self.rsi,
            &mut self.slope,
            &mut self.highest,
            &mut self.lowest,
        ] {
            values.resize(bars, 0.0);
        }
    }
}

/// Exponential moving average seeded with a simple mean; first valid index `period - 1`.
pub fn ema(close: &[f64], period: u32, out: &mut [f64]) {
    let n = period as usize;
    if close.len() < n {
        return;
    }
    let mut sum = 0.0;
    for price in &close[..n] {
        sum += price;
    }
    let mut average = sum / f64::from(period);
    out[n - 1] = average;
    let alpha = 2.0 / f64::from(period + 1);
    for (value, price) in out[n..].iter_mut().zip(&close[n..]) {
        let distance = price - average;
        let move_by = alpha * distance;
        average += move_by;
        *value = average;
    }
}

/// True range of bar `i >= 1`.
fn true_range(candles: &Candles, i: usize) -> f64 {
    let previous_close = candles.close[i - 1];
    let mut largest = candles.high[i] - candles.low[i];
    let up = (candles.high[i] - previous_close).abs();
    if up > largest {
        largest = up;
    }
    let down = (candles.low[i] - previous_close).abs();
    if down > largest {
        largest = down;
    }
    largest
}

/// Wilder average true range of [`ATR_PERIOD`] bars; first valid index `ATR_PERIOD`.
pub fn atr(candles: &Candles, out: &mut [f64]) {
    let n = ATR_PERIOD as usize;
    if candles.len() <= n {
        return;
    }
    let period = f64::from(ATR_PERIOD);
    let weight = f64::from(ATR_PERIOD - 1);
    let mut sum = 0.0;
    for i in 1..=n {
        sum += true_range(candles, i);
    }
    let mut average = sum / period;
    out[n] = average;
    for (i, value) in out.iter_mut().enumerate().skip(n + 1) {
        let scaled = average * weight;
        let total = scaled + true_range(candles, i);
        average = total / period;
        *value = average;
    }
}

/// Splits the change from `previous` to `current` into `(gain, loss)`, both positive or zero.
fn gain_loss(previous: f64, current: f64) -> (f64, f64) {
    let change = current - previous;
    if change > 0.0 {
        (change, 0.0)
    } else if change < 0.0 {
        (0.0, -change)
    } else {
        (0.0, 0.0)
    }
}

/// RSI value of an average gain and an average loss.
fn rsi_value(average_gain: f64, average_loss: f64) -> f64 {
    if average_loss == 0.0 {
        return if average_gain == 0.0 { 50.0 } else { 100.0 };
    }
    let strength = average_gain / average_loss;
    let divisor = 1.0 + strength;
    let fraction = 100.0 / divisor;
    100.0 - fraction
}

/// Wilder relative strength index of the closes; first valid index `period`.
pub fn rsi(close: &[f64], period: u32, out: &mut [f64]) {
    let n = period as usize;
    if close.len() <= n {
        return;
    }
    let divisor = f64::from(period);
    let weight = f64::from(period - 1);
    let (mut gains, mut losses) = (0.0, 0.0);
    for i in 1..=n {
        let (gain, loss) = gain_loss(close[i - 1], close[i]);
        gains += gain;
        losses += loss;
    }
    let mut average_gain = gains / divisor;
    let mut average_loss = losses / divisor;
    out[n] = rsi_value(average_gain, average_loss);
    for i in n + 1..close.len() {
        let (gain, loss) = gain_loss(close[i - 1], close[i]);
        average_gain = wilder(average_gain, gain, weight, divisor);
        average_loss = wilder(average_loss, loss, weight, divisor);
        out[i] = rsi_value(average_gain, average_loss);
    }
}

/// One step of Wilder smoothing: `(average * weight + value) / divisor`, rounded after each operation.
fn wilder(average: f64, value: f64, weight: f64, divisor: f64) -> f64 {
    let scaled = average * weight;
    let total = scaled + value;
    total / divisor
}

/// Linear-regression slope of the closes in bps per bar, computed directly; first valid index `len - 1`.
pub fn slope(close: &[f64], len: u32, out: &mut [f64]) {
    let n = len as usize;
    if close.len() < n {
        return;
    }
    let half = f64::from(len - 1) / 2.0;
    let weights: Vec<f64> = (0..len).map(|j| f64::from(j) - half).collect();
    let sxx = f64::from(len * (len * len - 1)) / 12.0;
    for (i, value) in out.iter_mut().enumerate().skip(n - 1) {
        let window = &close[i + 1 - n..=i];
        let mut sum = 0.0;
        for (weight, price) in weights.iter().zip(window) {
            let product = weight * price;
            sum += product;
        }
        let per_bar = sum / sxx;
        let relative = per_bar / close[i];
        *value = relative * 10_000.0;
    }
}

/// Highest high and lowest low of the `len` bars before each bar, scanned directly; first valid index `len`.
pub fn channel(candles: &Candles, len: u32, highest: &mut [f64], lowest: &mut [f64]) {
    let n = len as usize;
    for i in n..candles.len() {
        let mut top = candles.high[i - n];
        let mut bottom = candles.low[i - n];
        for (&high, &low) in candles.high[i - n..i].iter().zip(&candles.low[i - n..i]) {
            if high > top {
                top = high;
            }
            if low < bottom {
                bottom = low;
            }
        }
        highest[i] = top;
        lowest[i] = bottom;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Candles whose high and low are 1 above and below the close.
    fn candles(close: &[f64]) -> Candles {
        Candles {
            symbol: "X".to_owned(),
            open: close.to_vec(),
            high: close.iter().map(|c| c + 1.0).collect(),
            low: close.iter().map(|c| c - 1.0).collect(),
            close: close.to_vec(),
        }
    }

    #[test]
    fn ema_seed_and_recursion() {
        let mut out = [0.0; 5];
        ema(&[1.0, 2.0, 3.0, 8.0, 5.0], 3, &mut out);
        assert_eq!(out[2..], [2.0, 5.0, 5.0]);
    }

    #[test]
    fn true_range_covers_gaps() {
        let mut bars = candles(&[10.0, 10.0, 15.0, 5.0]);
        assert_eq!(true_range(&bars, 1), 2.0);
        assert_eq!(true_range(&bars, 2), 6.0);
        assert_eq!(true_range(&bars, 3), 11.0);
        bars.high[1] = 14.0;
        assert_eq!(true_range(&bars, 1), 5.0);
    }

    #[test]
    fn atr_seed_and_recursion() {
        let mut close = vec![10.0; 15];
        close.push(25.0);
        let mut out = vec![0.0; 16];
        atr(&candles(&close), &mut out);
        assert_eq!(out[14], 2.0);
        assert_eq!(out[15], (2.0 * 13.0 + 16.0) / 14.0);
    }

    #[test]
    fn rsi_values() {
        assert_eq!(rsi_value(0.0, 0.0), 50.0);
        assert_eq!(rsi_value(1.0, 0.0), 100.0);
        assert_eq!(rsi_value(0.0, 1.0), 0.0);
        assert_eq!(rsi_value(3.0, 1.0), 75.0);
        let mut out = [0.0; 4];
        rsi(&[10.0, 11.0, 10.0, 12.0], 2, &mut out);
        // Averages: 0.5 / 0.5, then (0.5 + 2) / 2 = 1.25 against (0.5 + 0) / 2 = 0.25.
        assert_eq!(out[2], 50.0);
        assert_eq!(out[3], 100.0 - 100.0 / 6.0);
    }

    #[test]
    fn slope_of_a_line() {
        let mut out = [0.0; 4];
        slope(&[2.0, 4.0, 6.0, 8.0], 3, &mut out);
        assert_eq!(out[2], 2.0 / 6.0 * 10_000.0);
        assert_eq!(out[3], 2_500.0);
    }

    #[test]
    fn channel_excludes_the_current_bar() {
        let (mut top, mut bottom) = ([0.0; 4], [0.0; 4]);
        channel(&candles(&[5.0, 3.0, 4.0, 99.0]), 2, &mut top, &mut bottom);
        assert_eq!(top[2..], [6.0, 5.0]);
        assert_eq!(bottom[2..], [2.0, 2.0]);
    }

    #[test]
    fn too_few_bars_write_nothing() {
        let bars = candles(&[1.0, 2.0]);
        let setting = crate::grid::settings(1)[0];
        let mut indicators = Indicators::default();
        indicators.compute(&bars, &setting);
        assert_eq!(indicators.ema_fast, [0.0, 0.0]);
        assert_eq!(indicators.slope, [0.0, 0.0]);
    }
}
