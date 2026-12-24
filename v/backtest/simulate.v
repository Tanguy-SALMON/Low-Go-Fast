module backtest

// Round-trip cost in bps: (3 fee + 2 slippage) per side, two sides.
const round_trip_cost_bps = 10.0

// UnitResult is the outcome of one setting on one symbol.
pub struct UnitResult {
pub mut:
	trades int
	wins   int
	net    f64 // sum of the trades' net returns, bps
	hash   u64 = fnv_offset // FNV-1a of the trades (entry index, exit index, side)
}

// Side is the state of the position.
enum Side {
	flat
	long
	short
}

// Position is the open trade; the prices are meaningful only when `side` is not flat.
struct Position {
mut:
	side   Side
	bar    int // index of the entry bar, filled at its open
	entry  f64
	stop   f64
	target f64
}

// Workspace holds the indicator arrays of one worker. They are allocated once and overwritten
// by every unit: nothing computed for a unit is reused by the next one.
struct Workspace {
mut:
	ema_fast []f64
	ema_slow []f64
	atr      []f64
	rsi      []f64
	slope    []f64
	highest  []f64
	lowest   []f64
}

// new_workspace allocates arrays for series of up to `bars` candles.
fn new_workspace(bars int) Workspace {
	return Workspace{
		ema_fast: []f64{len: bars}
		ema_slow: []f64{len: bars}
		atr:      []f64{len: bars}
		rsi:      []f64{len: bars}
		slope:    []f64{len: bars}
		highest:  []f64{len: bars}
		lowest:   []f64{len: bars}
	}
}

// compute recomputes every indicator of the setting from the candles.
fn (mut w Workspace) compute(series &Series, setting &Setting) {
	ema(series.close, setting.fast, mut w.ema_fast)
	ema(series.close, setting.slow, mut w.ema_slow)
	atr(series.high, series.low, series.close, mut w.atr)
	rsi(series.close, setting.rsi_n, mut w.rsi)
	slope(series.close, setting.slope_len, mut w.slope)
	channel(series.high, series.low, setting.brk, mut w.highest, mut w.lowest)
}

// run_unit backtests one setting on one symbol: indicators, then the simulation.
fn (mut w Workspace) run_unit(series &Series, setting &Setting) UnitResult {
	w.compute(series, setting)
	return w.simulate(series, setting)
}

// simulate walks the bars once. A signal on the close of bar t is filled at the open of bar
// t + 1; an exit on bar t may be followed by a new signal on the same bar.
@[direct_array_access]
fn (w &Workspace) simulate(series &Series, setting &Setting) UnitResult {
	slope_min := f64(setting.slope_min_c) / 100.0
	rsi_high := f64(setting.rsi_hi)
	rsi_low := f64(100 - setting.rsi_hi)
	stop_atr := f64(setting.kstop_t) / 10.0
	target_atr := f64(setting.ktgt_t) / 10.0
	warm := setting.warm_up()
	last := series.close.len - 1

	mut result := UnitResult{}
	mut position := Position{}
	for t in 0 .. series.close.len {
		// 1. Manage the open position.
		if position.side != .flat {
			timed_out := t - position.bar + 1 >= setting.hold || t == last
			price, closed := position.exit_price(series.open[t], series.high[t], series.low[t],
				series.close[t], timed_out)
			if closed {
				result.book(position, t, price)
				position.side = .flat
			}
		}
		// 2. Look for a signal on the close of this bar; the last bar has no next open.
		if position.side != .flat || t < warm || t >= last || !(w.atr[t] > 0.0) {
			continue
		}
		close := series.close[t]
		mut side := Side.flat
		if w.ema_fast[t] > w.ema_slow[t] && w.slope[t] > slope_min && w.rsi[t] < rsi_high
			&& close > w.highest[t] {
			side = .long
		} else if w.ema_fast[t] < w.ema_slow[t] && w.slope[t] < -slope_min && w.rsi[t] > rsi_low
			&& close < w.lowest[t] {
			side = .short
		}
		if side != .flat {
			stop_distance := stop_atr * w.atr[t]
			target_distance := target_atr * w.atr[t]
			position = open_position(side, t + 1, series.open[t + 1], stop_distance,
				target_distance)
		}
	}
	return result
}

// open_position fills an entry at `entry` on bar `bar` with its stop and target.
@[inline]
fn open_position(side Side, bar int, entry f64, stop_distance f64, target_distance f64) Position {
	is_long := side == .long
	return Position{
		side:   side
		bar:    bar
		entry:  entry
		stop:   if is_long { entry - stop_distance } else { entry + stop_distance }
		target: if is_long { entry + target_distance } else { entry - target_distance }
	}
}

// exit_price returns the exit price on a bar and whether the position exits there. The stop is
// checked before the target (pessimistic); a gap through a level fills at the open.
@[inline]
fn (p &Position) exit_price(open f64, high f64, low f64, close f64, timed_out bool) (f64, bool) {
	if p.side == .long {
		if open <= p.stop {
			return open, true
		}
		if low <= p.stop {
			return p.stop, true
		}
		if open >= p.target {
			return open, true
		}
		if high >= p.target {
			return p.target, true
		}
	} else {
		if open >= p.stop {
			return open, true
		}
		if high >= p.stop {
			return p.stop, true
		}
		if open <= p.target {
			return open, true
		}
		if low <= p.target {
			return p.target, true
		}
	}
	return close, timed_out
}

// book adds the trade closed at `price` on bar `exit_bar` to the result.
fn (mut r UnitResult) book(position &Position, exit_bar int, price f64) {
	is_long := position.side == .long
	diff := if is_long { price - position.entry } else { position.entry - price }
	relative := diff / position.entry
	gross := relative * bps
	net := gross - round_trip_cost_bps
	r.trades++
	if net > 0.0 {
		r.wins++
	}
	r.net = r.net + net
	r.hash = fnv_u64(r.hash, u64(position.bar))
	r.hash = fnv_u64(r.hash, u64(exit_bar))
	r.hash = fnv_u8(r.hash, if is_long { u8(1) } else { u8(2) })
}
