module main

const rules = Rules{
	slope_min:   0.1
	rsi_high:    70.0
	rsi_low:     30.0
	stop_atrs:   1.5
	target_atrs: 2.0
	hold:        3
}

// one_bar makes candles of a single bar followed by a neutral one, so bar 0 is not the last.
fn one_bar(open f64, high f64, low f64, close f64) Candles {
	return Candles{
		opens:  [open, 100.0]
		highs:  [high, 100.0]
		lows:   [low, 100.0]
		closes: [close, 100.0]
	}
}

// wave makes candles that trend up and down, from integers only.
fn wave(bars int) Candles {
	mut candles := Candles{
		name: 'WAVE'
	}
	mut price := 1000
	for i in 0 .. bars {
		open := price
		price += if (i / 150) % 2 == 0 { 2 } else { -2 }
		price += ((i * 7) % 5 - 2) * 3
		candles.opens << f64(open)
		candles.closes << f64(price)
		candles.highs << f64(int_max(open, price) + 1)
		candles.lows << f64(int_min(open, price) - 1)
	}
	return candles
}

fn test_grid_size_order_and_step() {
	grid := build_grid()
	assert grid.len == 2304
	assert grid[1].hold == 240 && grid[1].fast == 5
	assert grid[2303].sid == 2303 && grid[2303].fast == 20 && grid[2303].slow == 200
	assert select_settings(grid, 16).len == 144
	assert select_settings(grid, 5000).map(it.sid) == [0]
	assert new_rules(grid[0]).warm_up == 49
}

fn test_ema_is_seeded_with_the_mean() {
	mut out := []f64{len: 4}
	fill_ema([1.0, 2.0, 3.0, 6.0], 3, mut out)
	assert out[2..] == [2.0, 4.0]
}

fn test_true_range_uses_the_previous_close() {
	assert true_range(10.0, 8.0, 9.0) == 2.0
	assert true_range(10.0, 8.0, 5.0) == 5.0
	assert true_range(10.0, 8.0, 14.0) == 6.0
}

fn test_rsi_without_losses() {
	assert rsi_value(0.0, 0.0) == 50.0
	assert rsi_value(1.0, 0.0) == 100.0
	assert rsi_value(1.0, 1.0) == 50.0
	assert rsi_value(0.0, 1.0) == 0.0
}

fn test_slope_of_a_straight_line() {
	closes := [1.0, 2.0, 3.0, 4.0]
	mut out := []f64{len: 4}
	fill_slope(closes, slope_weights(4), mut out)
	assert out[3] == 2500.0 // 1 per bar on a close of 4
}

fn test_channel_excludes_the_current_bar() {
	values := [3.0, 1.0, 2.0, 9.0]
	mut out := []f64{len: 4}
	fill_channel_high(values, 2, mut out)
	assert out[2..] == [3.0, 2.0]
	fill_channel_low(values, 2, mut out)
	assert out[2..] == [1.0, 1.0]
}

// check_exit compares the exit of bar 0 with the expected price.
fn check_exit(candles Candles, position Position, expected f64) {
	closed, price := exit_price(&candles, &position, 0, 10)
	assert closed
	assert price == expected
}

fn test_exit_order() {
	long := Position{
		side:   .long
		entry:  100.0
		stop:   95.0
		target: 105.0
	}
	check_exit(one_bar(94.0, 106.0, 90.0, 100.0), long, 94.0) // stop gap
	check_exit(one_bar(100.0, 106.0, 95.0, 100.0), long, 95.0) // stop before target
	check_exit(one_bar(107.0, 108.0, 99.0, 100.0), long, 107.0) // target gap
	check_exit(one_bar(100.0, 105.0, 99.0, 100.0), long, 105.0) // target touch
	short := Position{
		side:   .short
		entry:  100.0
		stop:   105.0
		target: 95.0
	}
	check_exit(one_bar(106.0, 107.0, 90.0, 100.0), short, 106.0)
	check_exit(one_bar(100.0, 105.0, 94.0, 100.0), short, 105.0)
	check_exit(one_bar(94.0, 101.0, 90.0, 100.0), short, 94.0)
	check_exit(one_bar(100.0, 101.0, 95.0, 100.0), short, 95.0)
}

fn test_time_exit_counts_the_entry_bar() {
	candles := one_bar(100.0, 101.0, 99.0, 100.5)
	position := open_position(.long, 0, 100.0, 4.0, &rules)
	assert position.stop == 94.0 && position.target == 108.0
	open_on_bar_0, _ := exit_price(&candles, &position, 0, 2)
	assert !open_on_bar_0
	closed, price := exit_price(&candles, &position, 0, 1)
	assert closed && price == 100.5
	closed_at_end, _ := exit_price(&candles, &position, 1, 100)
	assert closed_at_end
}

fn test_booked_trade_pays_the_costs() {
	mut result := UnitResult{}
	position := open_position(.short, 7, 100.0, 4.0, &rules)
	result.book(&position, 9, 99.0)
	assert result.trades == 1 && result.wins == 1
	assert result.net == 90.0
	assert result.hash == fnv_byte(fnv_u64(fnv_u64(fnv_offset, 7), 9), 2)
}

fn test_results_do_not_depend_on_threads() {
	symbols := [wave(900), wave(700)]
	settings := select_settings(build_grid(), 200)
	reference := run_units(symbols, settings, 1)
	mut trades := 0
	for result in reference {
		trades += result.trades
	}
	assert trades > 0
	for threads in [2, 5, 40] {
		assert run_units(symbols, settings, threads) == reference
	}
}

fn test_short_symbols_do_not_trade() {
	for bars in [0, 1, 14, 49, 50] {
		assert run_units([wave(bars)], [build_grid()[0]], 1) == [UnitResult{}]
	}
}

fn test_arguments() {
	assert parse_args(['data', 'out', '4'])!.step == 1
	assert parse_args(['data', 'out', '4', '16'])!.step == 16
	for bad in [['data', 'out'], ['data', 'out', '0'], ['data', 'out', '1', '0'], ['data', 'out',
		'x'], ['data', 'out', '1.5'], ['data', 'out', '1', '2', '3']] {
		if config := parse_args(bad) {
			assert false, 'accepted ${bad} as ${config}'
		}
	}
}
