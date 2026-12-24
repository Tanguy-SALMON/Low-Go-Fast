module backtest

// Floating point rule for this file and simulate.v: one rounded operation per statement.
// A product is always stored in its own variable before it is added, and the flag below
// forbids the C compiler to fuse a multiplication with an addition (clang would do it inside
// one expression, gcc also across statements). TinyCC never fuses and has no such option.
$if !tinyc {
	#flag -ffp-contract=off
}

// The indicator functions fill `out[first valid index ..]` and leave the entries before it
// untouched: callers must not read them. Every array has the length of the input series, so
// all indices are in range by construction and bounds checks are turned off in these loops.

// Wilder ATR period, fixed for the whole grid.
const atr_period = 14

// Basis points per unit of return.
const bps = 10000.0

// ema writes the exponential moving average of `close` over `n` bars, seeded with the simple
// average of the first `n` closes. First valid index: n - 1.
@[direct_array_access]
fn ema(close []f64, n int, mut out []f64) {
	if close.len < n {
		return
	}
	mut sum := 0.0
	for i in 0 .. n {
		sum = sum + close[i]
	}
	mut value := sum / f64(n)
	out[n - 1] = value
	alpha := 2.0 / f64(n + 1)
	for i in n .. close.len {
		diff := close[i] - value
		move := alpha * diff
		value = value + move
		out[i] = value
	}
}

// true_range returns the largest of high - low, |high - prev_close| and |low - prev_close|.
@[inline]
fn true_range(high f64, low f64, prev_close f64) f64 {
	range := high - low
	up := abs(high - prev_close)
	down := abs(low - prev_close)
	mut largest := range
	if up > largest {
		largest = up
	}
	if down > largest {
		largest = down
	}
	return largest
}

// abs returns the absolute value of x.
@[inline]
fn abs(x f64) f64 {
	return if x < 0.0 { -x } else { x }
}

// atr writes Wilder's average true range over atr_period bars. First valid index: atr_period.
@[direct_array_access]
fn atr(high []f64, low []f64, close []f64, mut out []f64) {
	if close.len <= atr_period {
		return
	}
	mut sum := 0.0
	for i in 1 .. atr_period + 1 {
		sum = sum + true_range(high[i], low[i], close[i - 1])
	}
	mut value := sum / f64(atr_period)
	out[atr_period] = value
	for i in atr_period + 1 .. close.len {
		weighted := value * f64(atr_period - 1)
		total := weighted + true_range(high[i], low[i], close[i - 1])
		value = total / f64(atr_period)
		out[i] = value
	}
}

// rsi_value turns the average gain and loss into an RSI between 0 and 100.
@[inline]
fn rsi_value(avg_gain f64, avg_loss f64) f64 {
	if avg_loss == 0.0 {
		return if avg_gain == 0.0 { 50.0 } else { 100.0 }
	}
	ratio := avg_gain / avg_loss
	denominator := 1.0 + ratio
	fraction := 100.0 / denominator
	return 100.0 - fraction
}

// gain_loss splits a close-to-close change into its gain and its loss, both >= 0.
@[inline]
fn gain_loss(change f64) (f64, f64) {
	gain := if change > 0.0 { change } else { 0.0 }
	loss := if change < 0.0 { -change } else { 0.0 }
	return gain, loss
}

// rsi writes Wilder's relative strength index of `close` over `n` bars. First valid index: n.
@[direct_array_access]
fn rsi(close []f64, n int, mut out []f64) {
	if close.len <= n {
		return
	}
	mut sum_gain := 0.0
	mut sum_loss := 0.0
	for i in 1 .. n + 1 {
		gain, loss := gain_loss(close[i] - close[i - 1])
		sum_gain = sum_gain + gain
		sum_loss = sum_loss + loss
	}
	period := f64(n)
	previous := f64(n - 1)
	mut avg_gain := sum_gain / period
	mut avg_loss := sum_loss / period
	out[n] = rsi_value(avg_gain, avg_loss)
	for i in n + 1 .. close.len {
		gain, loss := gain_loss(close[i] - close[i - 1])
		weighted_gain := avg_gain * previous
		total_gain := weighted_gain + gain
		avg_gain = total_gain / period
		weighted_loss := avg_loss * previous
		total_loss := weighted_loss + loss
		avg_loss = total_loss / period
		out[i] = rsi_value(avg_gain, avg_loss)
	}
}

// slope writes the linear-regression slope of the last `n` closes, in bps of the current close
// per bar. The sum is computed directly for every bar, O(n), as the specification requires.
// First valid index: n - 1.
@[direct_array_access]
fn slope(close []f64, n int, mut out []f64) {
	half := f64(n - 1) / 2.0
	weights := []f64{len: n, init: f64(index) - half}
	sxx := f64(n * (n * n - 1)) / 12.0
	for i in n - 1 .. close.len {
		base := i - n + 1
		mut acc := 0.0
		for j in 0 .. n {
			product := weights[j] * close[base + j]
			acc = acc + product
		}
		per_bar := acc / sxx
		relative := per_bar / close[i]
		out[i] = relative * bps
	}
}

// channel writes the highest high and the lowest low of the `n` bars before each bar (the bar
// itself excluded), scanning them directly, O(n) per bar. First valid index: n.
@[direct_array_access]
fn channel(high []f64, low []f64, n int, mut highest []f64, mut lowest []f64) {
	for i in n .. high.len {
		mut top := high[i - n]
		mut bottom := low[i - n]
		for j in i - n + 1 .. i {
			if high[j] > top {
				top = high[j]
			}
			if low[j] < bottom {
				bottom = low[j]
			}
		}
		highest[i] = top
		lowest[i] = bottom
	}
}
