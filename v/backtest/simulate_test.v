module backtest

const long_trade = Position{
	side:   .long
	bar:    3
	entry:  100.0
	stop:   98.0
	target: 104.0
}

const short_trade = Position{
	side:   .short
	bar:    3
	entry:  100.0
	stop:   102.0
	target: 96.0
}

// check_exit asserts the exit of `position` on the bar open, high, low, close.
fn check_exit(position Position, bar [4]f64, timed_out bool, price f64, closed bool) {
	got_price, got_closed := position.exit_price(bar[0], bar[1], bar[2], bar[3], timed_out)
	assert got_closed == closed
	if closed {
		assert got_price == price
	}
}

fn test_long_exits() {
	check_exit(long_trade, [97.0, 105.0, 96.0, 99.0]!, false, 97.0, true) // stop gap
	check_exit(long_trade, [100.0, 105.0, 98.0, 99.0]!, false, 98.0, true) // stop before target
	check_exit(long_trade, [105.0, 106.0, 99.0, 99.0]!, false, 105.0, true) // target gap
	check_exit(long_trade, [100.0, 104.0, 99.0, 99.0]!, false, 104.0, true) // target touch
	check_exit(long_trade, [100.0, 101.0, 99.0, 99.5]!, true, 99.5, true) // time
	check_exit(long_trade, [100.0, 101.0, 99.0, 99.5]!, false, 0.0, false)
}

fn test_short_exits() {
	check_exit(short_trade, [103.0, 104.0, 95.0, 99.0]!, false, 103.0, true) // stop gap
	check_exit(short_trade, [100.0, 102.0, 95.0, 99.0]!, false, 102.0, true) // stop before target
	check_exit(short_trade, [95.0, 101.0, 94.0, 99.0]!, false, 95.0, true) // target gap
	check_exit(short_trade, [100.0, 101.0, 96.0, 99.0]!, false, 96.0, true) // target touch
	check_exit(short_trade, [100.0, 101.0, 99.0, 99.5]!, true, 99.5, true) // time
	check_exit(short_trade, [100.0, 101.0, 99.0, 99.5]!, false, 0.0, false)
}

fn test_book_charges_the_cost_and_counts_wins() {
	mut result := UnitResult{}
	result.book(long_trade, 5, 104.0)
	assert result.trades == 1
	assert result.wins == 1
	assert abs(result.net - 390.0) < 1e-9
	result.book(short_trade, 9, 100.0)
	assert result.trades == 2
	assert result.wins == 1
	assert abs(result.net - 380.0) < 1e-9
}

fn test_fnv1a_known_values() {
	assert fnv_u8(fnv_offset, `a`) == u64(0xaf63dc4c8601ec8c)
	mut by_byte := fnv_offset
	for value in [u8(0x02), 0x01, 0, 0, 0, 0, 0, 0] {
		by_byte = fnv_u8(by_byte, value)
	}
	assert fnv_u64(fnv_offset, 0x0102) == by_byte
}

fn test_grid_order_and_warm_up() {
	grid := build_grid()
	assert grid.len == 2304
	assert grid[0] == Setting{5, 50, 20, 10, 20, 9, 70, 15, 20, 60}
	assert grid[1].hold == 240
	assert grid[2].ktgt_t == 40
	assert grid[2303] == Setting{20, 200, 40, 40, 40, 14, 80, 25, 40, 240}
	for setting in grid {
		assert setting.warm_up() == setting.slow - 1
	}
}

fn test_select_units() {
	assert select_units(2304, 7, 1).len == 16128
	units := select_units(2304, 7, 16)
	assert units.len == 1008
	assert units[0] == Unit{0, 0}
	assert units[8] == Unit{16, 1}
	assert units.last() == Unit{2288, 6}
}

// wave_series builds a deterministic saw-tooth market that triggers trades on both sides.
fn wave_series(symbol string, bars int) Series {
	mut series := Series{
		symbol: symbol
	}
	mut price := 100.0
	for i in 0 .. bars {
		open := price
		drift := if (i / 150) % 2 == 0 { 0.05 } else { -0.05 }
		wiggle := if i % 3 == 0 { -0.2 } else { 0.1 }
		price = price + drift + wiggle
		series.ts << i64(i) * 60
		series.open << open
		series.high << if open > price { open + 0.02 } else { price + 0.02 }
		series.low << if open < price { open - 0.02 } else { price - 0.02 }
		series.close << price
	}
	return series
}

fn test_results_do_not_depend_on_the_thread_count() {
	series := [wave_series('A', 1500), wave_series('B', 900)]
	settings := build_grid()
	units := select_units(settings.len, series.len, 64)
	single := run_units(series, settings, units, 1)
	assert sum_results(single).trades > 0
	assert run_units(series, settings, units, 4) == single
}

fn test_empty_series_has_no_trade() {
	results := run_units([Series{}], build_grid()[..1], [Unit{0, 0}], 1)
	assert results == [UnitResult{}]
}
