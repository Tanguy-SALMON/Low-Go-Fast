module main

const cost_bps = 10.0 // (3 bps fee + 2 bps slippage) x 2 sides, taken from the trade result

// Side is the state of the position; long and short are also the side bytes of the trade hash.
enum Side as u8 {
	flat  = 0
	long  = 1
	short = 2
}

// Rules holds the thresholds of a setting, converted once to f64.
struct Rules {
	slope_min   f64
	rsi_high    f64
	rsi_low     f64
	stop_atrs   f64
	target_atrs f64
	hold        int
	warm_up     int // first bar where every indicator is valid
}

// Position is the open position, or a flat one.
struct Position {
	side      Side
	entry_bar int
	entry     f64
	stop      f64
	target    f64
}

// UnitResult is what one unit (one symbol, one setting) adds to the output.
struct UnitResult {
mut:
	trades int
	wins   int
	net    f64
	hash   u64 = fnv_offset
}

// new_rules converts the integer fields of a setting (SPEC.md section 5).
fn new_rules(s &Setting) Rules {
	mut warm_up := atr_n
	for first_valid in [s.slow - 1, s.fast - 1, s.rsi_n, s.slope_len - 1, s.brk] {
		if first_valid > warm_up {
			warm_up = first_valid
		}
	}
	return Rules{
		slope_min:   f64(s.slope_min_c) / 100.0
		rsi_high:    f64(s.rsi_hi)
		rsi_low:     f64(100 - s.rsi_hi)
		stop_atrs:   f64(s.kstop_t) / 10.0
		target_atrs: f64(s.ktgt_t) / 10.0
		hold:        s.hold
		warm_up:     warm_up
	}
}

// simulate trades one symbol with one setting. A signal uses bars up to t only and is filled at
// the open of bar t + 1.
fn simulate(candles &Candles, ind &Indicators, rules &Rules) UnitResult {
	last := candles.closes.len - 1
	mut result := UnitResult{}
	mut position := Position{}
	for t in 0 .. candles.closes.len {
		// Step 1: manage the open position on bar t.
		if position.side != .flat {
			closed, price := exit_price(candles, &position, t, rules.hold)
			if closed {
				result.book(&position, t, price)
				position = Position{}
			}
		}
		// Step 2: signal on the close of bar t. The last bar has no next open to fill at.
		if position.side == .flat && t >= rules.warm_up && t < last {
			side := signal(candles.closes[t], ind, rules, t)
			if side != .flat {
				position = open_position(side, t + 1, candles.opens[t + 1], ind.atr[t], rules)
			}
		}
	}
	return result
}

// signal returns the side to open after the close of bar t, or flat.
fn signal(close f64, ind &Indicators, rules &Rules, t int) Side {
	if !(ind.atr[t] > 0.0) {
		return .flat
	}
	fast, slow := ind.ema_fast[t], ind.ema_slow[t]
	slope, rsi := ind.slope[t], ind.rsi[t]
	if fast > slow && slope > rules.slope_min && rsi < rules.rsi_high && close > ind.channel_high[t] {
		return .long
	}
	if fast < slow && slope < -rules.slope_min && rsi > rules.rsi_low && close < ind.channel_low[t] {
		return .short
	}
	return .flat
}

// open_position fills a signal at `entry` and sets its stop and target from the ATR of the
// signal bar.
fn open_position(side Side, entry_bar int, entry f64, atr f64, rules &Rules) Position {
	stop_distance := rules.stop_atrs * atr
	target_distance := rules.target_atrs * atr
	is_long := side == .long
	return Position{
		side:      side
		entry_bar: entry_bar
		entry:     entry
		stop:      if is_long { entry - stop_distance } else { entry + stop_distance }
		target:    if is_long { entry + target_distance } else { entry - target_distance }
	}
}

// exit_price tells whether the position closes on bar t, and at which price. The order is: stop
// gap, stop touch, target gap, target touch, then time exit or end of data.
fn exit_price(candles &Candles, position &Position, t int, hold int) (bool, f64) {
	open, high, low := candles.opens[t], candles.highs[t], candles.lows[t]
	stop, target := position.stop, position.target
	if position.side == .long {
		if open <= stop {
			return true, open
		}
		if low <= stop {
			return true, stop
		}
		if open >= target {
			return true, open
		}
		if high >= target {
			return true, target
		}
	} else {
		if open >= stop {
			return true, open
		}
		if high >= stop {
			return true, stop
		}
		if open <= target {
			return true, open
		}
		if low <= target {
			return true, target
		}
	}
	// The entry bar counts as the first bar held.
	timed_out := t - position.entry_bar + 1 >= hold
	return timed_out || t == candles.closes.len - 1, candles.closes[t]
}

// book adds a closed trade: its net result in bps after costs, and its hash.
fn (mut r UnitResult) book(position &Position, exit_bar int, price f64) {
	entry := position.entry
	gain := if position.side == .long { price - entry } else { entry - price }
	relative := gain / entry
	gross_bps := relative * 10000.0
	net_bps := gross_bps - cost_bps
	r.trades++
	if net_bps > 0.0 {
		r.wins++
	}
	r.net = r.net + net_bps
	r.hash = fnv_u64(r.hash, u64(position.entry_bar))
	r.hash = fnv_u64(r.hash, u64(exit_bar))
	r.hash = fnv_byte(r.hash, u8(position.side))
}
