module main

const atr_n = 14

// Indicators holds the indicator arrays of one unit. One instance is allocated per worker, for
// the longest symbol, and overwritten by each unit. Entries before an indicator's first valid
// index are stale and never read: the simulation starts after the warm-up.
struct Indicators {
mut:
	ema_fast     []f64
	ema_slow     []f64
	atr          []f64
	rsi          []f64
	slope        []f64
	channel_high []f64
	channel_low  []f64
	weights      []f64 // regression weights, one per bar of the slope window
}

// new_indicators allocates the arrays for symbols of at most `bars` candles.
fn new_indicators(bars int) Indicators {
	return Indicators{
		ema_fast:     []f64{len: bars}
		ema_slow:     []f64{len: bars}
		atr:          []f64{len: bars}
		rsi:          []f64{len: bars}
		slope:        []f64{len: bars}
		channel_high: []f64{len: bars}
		channel_low:  []f64{len: bars}
	}
}

// compute fills every indicator of one unit from the candles; nothing is kept between units.
fn (mut ind Indicators) compute(candles &Candles, setting &Setting) {
	fill_ema(candles.closes, setting.fast, mut ind.ema_fast)
	fill_ema(candles.closes, setting.slow, mut ind.ema_slow)
	fill_atr(candles.highs, candles.lows, candles.closes, mut ind.atr)
	fill_rsi(candles.closes, setting.rsi_n, mut ind.rsi)
	ind.weights = slope_weights(setting.slope_len)
	fill_slope(candles.closes, ind.weights, mut ind.slope)
	fill_channel_high(candles.highs, setting.brk, mut ind.channel_high)
	fill_channel_low(candles.lows, setting.brk, mut ind.channel_low)
}

// fill_ema writes the EMA of `n` closes, seeded with their mean. First valid index: n - 1.
fn fill_ema(closes []f64, n int, mut out []f64) {
	if closes.len < n {
		return
	}
	mut sum := 0.0
	for close in closes[..n] {
		sum = sum + close
	}
	mut ema := sum / f64(n)
	out[n - 1] = ema
	alpha := 2.0 / f64(n + 1)
	for i in n .. closes.len {
		diff := closes[i] - ema
		move := alpha * diff
		ema = ema + move
		out[i] = ema
	}
}

// true_range returns the largest of high - low and the distances to the previous close.
fn true_range(high f64, low f64, previous_close f64) f64 {
	mut largest := high - low
	up := distance(high, previous_close)
	if up > largest {
		largest = up
	}
	down := distance(low, previous_close)
	if down > largest {
		largest = down
	}
	return largest
}

// distance returns |a - b|.
fn distance(a f64, b f64) f64 {
	diff := a - b
	return if diff < 0.0 { -diff } else { diff }
}

// fill_atr writes the Wilder ATR(14). First valid index: 14.
fn fill_atr(highs []f64, lows []f64, closes []f64, mut out []f64) {
	if closes.len <= atr_n {
		return
	}
	mut sum := 0.0
	for i in 1 .. atr_n + 1 {
		tr := true_range(highs[i], lows[i], closes[i - 1])
		sum = sum + tr
	}
	mut atr := sum / f64(atr_n)
	out[atr_n] = atr
	for i in atr_n + 1 .. closes.len {
		tr := true_range(highs[i], lows[i], closes[i - 1])
		atr = wilder_step(atr, tr, atr_n)
		out[i] = atr
	}
}

// split_change returns the gain and the loss (both >= 0) of a close to close change.
fn split_change(change f64) (f64, f64) {
	if change > 0.0 {
		return change, 0.0
	}
	if change < 0.0 {
		return 0.0, -change
	}
	return 0.0, 0.0
}

// rsi_value turns the average gain and loss into the RSI; without losses it is 100, or 50 when
// there is no gain either.
fn rsi_value(average_gain f64, average_loss f64) f64 {
	if average_loss == 0.0 {
		return if average_gain == 0.0 { 50.0 } else { 100.0 }
	}
	ratio := average_gain / average_loss
	divisor := 1.0 + ratio
	fraction := 100.0 / divisor
	return 100.0 - fraction
}

// wilder_step returns the next Wilder average: average * (n - 1), plus value, divided by n.
fn wilder_step(average f64, value f64, n int) f64 {
	weighted := average * f64(n - 1)
	total := weighted + value
	return total / f64(n)
}

// fill_rsi writes the Wilder RSI of `n` changes. First valid index: n.
fn fill_rsi(closes []f64, n int, mut out []f64) {
	if closes.len <= n {
		return
	}
	mut sum_gain := 0.0
	mut sum_loss := 0.0
	for i in 1 .. n + 1 {
		change := closes[i] - closes[i - 1]
		gain, loss := split_change(change)
		sum_gain = sum_gain + gain
		sum_loss = sum_loss + loss
	}
	mut average_gain := sum_gain / f64(n)
	mut average_loss := sum_loss / f64(n)
	out[n] = rsi_value(average_gain, average_loss)
	for i in n + 1 .. closes.len {
		change := closes[i] - closes[i - 1]
		gain, loss := split_change(change)
		average_gain = wilder_step(average_gain, gain, n)
		average_loss = wilder_step(average_loss, loss, n)
		out[i] = rsi_value(average_gain, average_loss)
	}
}

// slope_weights returns j - (len - 1) / 2 for each bar j of the regression window.
fn slope_weights(len int) []f64 {
	half := f64(len - 1) / 2.0
	return []f64{len: len, init: f64(index) - half}
}

// fill_slope writes the linear regression slope in bps of the close per bar, recomputed over
// the whole window at each bar (oldest first). First valid index: weights.len - 1.
fn fill_slope(closes []f64, weights []f64, mut out []f64) {
	len := weights.len
	sxx := f64(len * (len * len - 1)) / 12.0
	for i in len - 1 .. closes.len {
		base := i - len + 1
		mut acc := 0.0
		for j, weight in weights {
			product := weight * closes[base + j]
			acc = acc + product
		}
		slope := acc / sxx
		relative := slope / closes[i]
		out[i] = relative * 10000.0
	}
}

// fill_channel_high writes the highest high of the `n` bars before each bar, scanning all of
// them. First valid index: n.
fn fill_channel_high(highs []f64, n int, mut out []f64) {
	for i in n .. highs.len {
		mut highest := highs[i - n]
		for j in i - n .. i {
			high := highs[j]
			if high > highest {
				highest = high
			}
		}
		out[i] = highest
	}
}

// fill_channel_low writes the lowest low of the `n` bars before each bar, scanning all of them.
// First valid index: n.
fn fill_channel_low(lows []f64, n int, mut out []f64) {
	for i in n .. lows.len {
		mut lowest := lows[i - n]
		for j in i - n .. i {
			low := lows[j]
			if low < lowest {
				lowest = low
			}
		}
		out[i] = lowest
	}
}
