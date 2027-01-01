//! The breakout strategy: one setting simulated on one symbol.

use candles.{Candles}
use fnv
use grid.{Setting}
use indicators
use rounding.{rounded}

const ATR_BARS: i64 = 14
const COST_BPS: f64 = 10.0
const FLAT: i64 = 0
const LONG: i64 = 1
const SHORT: i64 = -1

/// Indicator arrays, allocated once per worker and overwritten by each unit.
pub struct Scratch {
    ema_fast: Vec[f64],
    ema_slow: Vec[f64],
    atr: Vec[f64],
    rsi: Vec[f64],
    slope: Vec[f64],
    top: Vec[f64],
    bottom: Vec[f64],
}

impl Scratch {
    /// Makes room for symbols of up to `bars` candles.
    pub fn new(bars: i64) -> Scratch {
        Scratch {
            ema_fast: Vec.zeroed(bars),
            ema_slow: Vec.zeroed(bars),
            atr: Vec.zeroed(bars),
            rsi: Vec.zeroed(bars),
            slope: Vec.zeroed(bars),
            top: Vec.zeroed(bars),
            bottom: Vec.zeroed(bars),
        }
    }

    /// Computes every indicator of `s` on `c`.
    fn fill(mut self, c: Candles, s: Setting) {
        indicators.ema(mut self.ema_fast, c.close, s.fast)
        indicators.ema(mut self.ema_slow, c.close, s.slow)
        indicators.atr(mut self.atr, c.high, c.low, c.close, ATR_BARS)
        indicators.rsi(mut self.rsi, c.close, s.rsi_n)
        indicators.slope(mut self.slope, c.close, s.slope_len)
        indicators.channel(mut self.top, mut self.bottom, c.high, c.low, s.brk)
    }
}

/// Outcome of one setting on one symbol.
pub struct UnitResult {
    pub trades: i64,
    pub wins: i64,
    pub net: f64,
    pub hash: u64,
}

impl UnitResult {
    /// The result of a unit without any trade.
    pub fn empty() -> UnitResult {
        UnitResult { trades: 0, wins: 0, net: 0.0, hash: fnv.OFFSET }
    }

    /// Books the trade `p` closed at `price` on bar `exit_bar`.
    fn book(mut self, p: Position, price: f64, exit_bar: i64) {
        let move_ = if p.side == LONG { price - p.entry } else { p.entry - price }
        let net = rounded(move_ / p.entry * 10000.0) - COST_BPS
        self.trades += 1
        if net > 0.0 { self.wins += 1 }
        self.net = self.net + net
        let bars = fnv.add_u64(fnv.add_u64(self.hash, p.entry_bar as u64), exit_bar as u64)
        self.hash = fnv.add_byte(bars, if p.side == LONG { 1 } else { 2 })
    }
}

/// The open position; the other fields mean nothing while `side` is `FLAT`.
struct Position {
    side: i64,
    entry_bar: i64,
    entry: f64,
    stop: f64,
    target: f64,
}

/// Thresholds of a setting, in the units of the indicators.
struct Limits {
    warm: i64,
    slope_min: f64,
    rsi_high: f64,
    rsi_low: f64,
}

fn larger(a: i64, b: i64) -> i64 {
    if a > b { a } else { b }
}

impl Limits {
    fn of_setting(s: Setting) -> Limits {
        let averages = larger(s.slow - 1, s.fast - 1)
        let oscillators = larger(ATR_BARS, s.rsi_n)
        let windows = larger(s.slope_len - 1, s.brk)
        Limits {
            warm: larger(averages, larger(oscillators, windows)),
            slope_min: (s.slope_min_c as f64) / 100.0,
            rsi_high: s.rsi_hi as f64,
            rsi_low: (100 - s.rsi_hi) as f64,
        }
    }
}

/// Finds whether bar `t` closes `p` on a price level, and at which `price`.
/// The stop comes before the target, and a gap fills at the open.
fn level_exit(c: Candles, p: Position, t: i64, mut price: f64) -> bool {
    let open = c.open[t]
    if p.side == LONG {
        if open <= p.stop { price = open; return true }
        if c.low[t] <= p.stop { price = p.stop; return true }
        if open >= p.target { price = open; return true }
        if c.high[t] >= p.target { price = p.target; return true }
    } else {
        if open >= p.stop { price = open; return true }
        if c.high[t] >= p.stop { price = p.stop; return true }
        if open <= p.target { price = open; return true }
        if c.low[t] <= p.target { price = p.target; return true }
    }
    false
}

/// Side to take after the close of bar `t`, from bars up to `t` only.
fn signal(x: Scratch, close: f64, lim: Limits, t: i64) -> i64 {
    if !(x.atr[t] > 0.0) { return FLAT }
    let fast = x.ema_fast[t]
    let slow = x.ema_slow[t]
    if fast > slow && x.slope[t] > lim.slope_min && x.rsi[t] < lim.rsi_high && close > x.top[t] {
        return LONG
    }
    if fast < slow && x.slope[t] < -lim.slope_min && x.rsi[t] > lim.rsi_low && close < x.bottom[t] {
        return SHORT
    }
    FLAT
}

/// Recomputes the indicators of `s` on `c`, then replays the strategy.
pub fn run_unit(c: Candles, s: Setting, mut scratch: Scratch) -> UnitResult {
    scratch.fill(c, s)
    let lim = Limits.of_setting(s)
    let stop_factor = (s.kstop_t as f64) / 10.0
    let target_factor = (s.ktgt_t as f64) / 10.0
    let last = c.len() - 1
    var result = UnitResult.empty()
    var p = Position { side: FLAT, entry_bar: 0, entry: 0.0, stop: 0.0, target: 0.0 }
    for t in 0..c.len() {
        if p.side != FLAT {
            var price = c.close[t]
            let timed_out = t - p.entry_bar + 1 >= s.hold || t == last
            if level_exit(c, p, t, mut price) || timed_out {
                result.book(p, price, t)
                p.side = FLAT
            }
        }
        if p.side == FLAT && t >= lim.warm && t < last {
            p.side = signal(scratch, c.close[t], lim, t)
            if p.side != FLAT {
                let to_stop = rounded(stop_factor * scratch.atr[t])
                let to_target = rounded(target_factor * scratch.atr[t])
                p.entry_bar = t + 1
                p.entry = c.open[t + 1]
                p.stop = if p.side == LONG { p.entry - to_stop } else { p.entry + to_stop }
                p.target = if p.side == LONG { p.entry + to_target } else { p.entry - to_target }
            }
        }
    }
    result
}

fn one_bar(open: f64, high: f64, low: f64, close: f64) -> Candles {
    Candles { symbol: "T", open: [open], high: [high], low: [low], close: [close] }
}

test "a bar touching both levels exits at the stop" {
    let p = Position { side: LONG, entry_bar: 0, entry: 100.0, stop: 99.0, target: 102.0 }
    var price: f64 = 0.0
    assert level_exit(one_bar(100.0, 103.0, 98.0, 101.0), p, 0, mut price) && price == 99.0
    assert level_exit(one_bar(98.5, 103.0, 98.0, 101.0), p, 0, mut price) && price == 98.5
    assert level_exit(one_bar(103.0, 104.0, 102.5, 103.0), p, 0, mut price) && price == 103.0
    assert !level_exit(one_bar(100.0, 101.0, 99.5, 101.0), p, 0, mut price)
}

test "short levels are mirrored" {
    let p = Position { side: SHORT, entry_bar: 0, entry: 100.0, stop: 101.0, target: 98.0 }
    var price: f64 = 0.0
    assert level_exit(one_bar(100.0, 102.0, 97.0, 99.0), p, 0, mut price) && price == 101.0
    assert level_exit(one_bar(100.0, 100.5, 97.0, 99.0), p, 0, mut price) && price == 98.0
}

test "costs are taken from each trade" {
    var r = UnitResult.empty()
    let p = Position { side: SHORT, entry_bar: 1, entry: 100.0, stop: 0.0, target: 0.0 }
    r.book(p, 99.0, 2)
    assert r.trades == 1 && r.wins == 1 && r.net == 90.0
    r.book(p, 100.0, 3)
    assert r.trades == 2 && r.wins == 1 && r.net == 80.0
}
