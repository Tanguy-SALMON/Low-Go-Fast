module backtest

fn test_ema_seed_and_recursion() {
	mut out := []f64{len: 5}
	ema([1.0, 2.0, 3.0, 5.0, 3.0], 3, mut out)
	// seed (1+2+3)/3 = 2, alpha 0.5
	assert out[2..] == [2.0, 3.5, 3.25]
}

fn test_true_range_takes_the_largest() {
	assert true_range(10.0, 8.0, 9.0) == 2.0
	assert true_range(10.0, 8.0, 5.0) == 5.0
	assert true_range(10.0, 8.0, 14.0) == 6.0
}

fn test_atr_seed_and_wilder_smoothing() {
	bars := 16
	close := []f64{len: bars, init: 10.0}
	mut high := []f64{len: bars, init: 11.0}
	low := []f64{len: bars, init: 9.0}
	high[15] = 25.0 // true range 16 instead of 2
	mut out := []f64{len: bars}
	atr(high, low, close, mut out)
	assert out[14] == 2.0
	assert out[15] == 3.0 // (2 * 13 + 16) / 14
}

fn test_rsi_edge_values() {
	assert rsi_value(0.0, 0.0) == 50.0
	assert rsi_value(1.0, 0.0) == 100.0
	assert rsi_value(0.0, 1.0) == 0.0
	assert rsi_value(3.0, 1.0) == 75.0
}

fn test_rsi_series() {
	mut out := []f64{len: 4}
	rsi([1.0, 2.0, 1.0, 3.0], 2, mut out)
	assert out[2] == 50.0 // average gain 0.5, average loss 0.5
	assert out[3] == rsi_value(1.25, 0.25)
}

fn test_slope_of_a_line_is_its_step_in_bps() {
	mut out := []f64{len: 5}
	slope([1.0, 2.0, 3.0, 4.0, 5.0], 3, mut out)
	assert abs(out[2] - 10000.0 / 3.0) < 1e-9
	assert out[3] == 2500.0
	assert out[4] == 2000.0
}

fn test_channel_excludes_the_current_bar() {
	mut highest := []f64{len: 4}
	mut lowest := []f64{len: 4}
	channel([1.0, 5.0, 3.0, 9.0], [0.5, 4.0, 2.0, 0.1], 2, mut highest, mut lowest)
	assert highest[2..] == [5.0, 5.0]
	assert lowest[2..] == [0.5, 2.0]
}

fn test_series_shorter_than_the_period_is_left_untouched() {
	short := [1.0, 2.0]
	mut out := [7.0, 7.0]
	mut other := [7.0, 7.0]
	ema(short, 3, mut out)
	atr(short, short, short, mut out)
	rsi(short, 2, mut out)
	slope(short, 3, mut out)
	channel(short, short, 2, mut out, mut other)
	assert out == [7.0, 7.0]
	assert other == [7.0, 7.0]
}
