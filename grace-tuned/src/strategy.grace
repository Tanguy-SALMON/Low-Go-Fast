//! The breakout strategy: one setting simulated on one symbol.

use std.simd.{f64x4}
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
        let periods = indicators.Periods { fast: s.fast, slow: s.slow, atr: ATR_BARS, rsi: s.rsi_n }
        let start = larger(larger(s.fast, s.slow), larger(ATR_BARS, s.rsi_n) + 1)
        indicators.recursive(
            mut self.ema_fast, mut self.ema_slow, mut self.atr, mut self.rsi,
            c.high, c.low, c.close, periods, start
        )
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

fn smaller(a: i64, b: i64) -> i64 {
    if a < b { a } else { b }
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
@inline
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
@inline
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

/// Skips the bars from `from` on which `signal` is `FLAT`, four at a time.
/// Stops on a bar with a signal, or less than four bars before `last`.
@hot
fn skip_flat(
    close: Vec[f64], top: Vec[f64], bottom: Vec[f64], slope: Vec[f64],
    fast: Vec[f64], slow: Vec[f64], rsi: Vec[f64], atr: Vec[f64],
    lim: Limits, from: i64, last: i64
) -> i64
    requires from >= 0 && last >= 0 && last <= close.len() && last <= top.len() && last <= bottom.len()
        && last <= slope.len() && last <= fast.len() && last <= slow.len()
        && last <= rsi.len() && last <= atr.len()
{
    let slope_min = f64x4.splat(lim.slope_min)
    let slope_max = f64x4.splat(-lim.slope_min)
    let rsi_high = f64x4.splat(lim.rsi_high)
    let rsi_low = f64x4.splat(lim.rsi_low)
    var t = from
    while t <= last - 4 {
        let price = f64x4.load_vec(close, t)
        let lean = f64x4.load_vec(slope, t)
        let quick = f64x4.load_vec(fast, t)
        let calm = f64x4.load_vec(slow, t)
        let heat = f64x4.load_vec(rsi, t)
        let long = price.gt(f64x4.load_vec(top, t)) & lean.gt(slope_min)
            & quick.gt(calm) & heat.lt(rsi_high)
        let short = price.lt(f64x4.load_vec(bottom, t)) & lean.lt(slope_max)
            & quick.lt(calm) & heat.gt(rsi_low)
        let found = ((long | short) & f64x4.load_vec(atr, t).gt(f64x4.zero())).first_set()
        if found >= 0 { return t + found }
        t += 4
    }
    t
}

/// First bar from `from` that closes `p`, and the exit `price`.
@hot
fn exit_bar(c: Candles, p: Position, hold: i64, from: i64, mut price: f64) -> i64 {
    let last = larger(from, smaller(p.entry_bar + hold, c.len()) - 1)
    for t in from..last {
        if level_exit(c, p, t, mut price) { return t }
    }
    if !level_exit(c, p, last, mut price) { price = c.close[last] }
    last
}

/// Recomputes the indicators of `s` on `c`, then replays the strategy.
@hot
pub fn run_unit(c: Candles, s: Setting, mut scratch: Scratch) -> UnitResult {
    scratch.fill(c, s)
    let lim = Limits.of_setting(s)
    let stop_factor = (s.kstop_t as f64) / 10.0
    let target_factor = (s.ktgt_t as f64) / 10.0
    let last = c.len() - 1
    var result = UnitResult.empty()
    var p = Position { side: FLAT, entry_bar: 0, entry: 0.0, stop: 0.0, target: 0.0 }
    var t = lim.warm
    while t < last {
        t = skip_flat(
            c.close, scratch.top, scratch.bottom, scratch.slope, scratch.ema_fast,
            scratch.ema_slow, scratch.rsi, scratch.atr, lim, t, last
        )
        p.side = if t < last { signal(scratch, c.close[t], lim, t) } else { FLAT }
        if p.side == FLAT {
            t += 1
            continue
        }
        let to_stop = rounded(stop_factor * scratch.atr[t])
        let to_target = rounded(target_factor * scratch.atr[t])
        p.entry_bar = t + 1
        p.entry = c.open[t + 1]
        p.stop = if p.side == LONG { p.entry - to_stop } else { p.entry + to_stop }
        p.target = if p.side == LONG { p.entry + to_target } else { p.entry - to_target }
        // The next signal may come from the bar of the exit.
        var price: f64 = 0.0
        t = exit_bar(c, p, s.hold, t + 1, mut price)
        result.book(p, price, t)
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

test "skipping flat bars never passes a signal" {
    var x = Scratch.new(47)
    var close: Vec[f64] = Vec.new()
    for t in 0..47 {
        close.push((t * 7 % 11) as f64)
        x.top[t] = 5.0
        x.bottom[t] = 5.0
        x.slope[t] = ((t * 5 % 7) as f64) - 3.0
        x.ema_fast[t] = (t * 3 % 5) as f64
        x.ema_slow[t] = 2.0
        x.rsi[t] = (t * 13 % 100) as f64
        x.atr[t] = (t % 6) as f64
    }
    let lim = Limits { warm: 0, slope_min: 0.5, rsi_high: 80.0, rsi_low: 20.0 }
    var signals: i64 = 0
    for from in 0..47 {
        if signal(x, close[from], lim, from) != FLAT { signals += 1 }
        let t = skip_flat(
            close, x.top, x.bottom, x.slope, x.ema_fast, x.ema_slow, x.rsi, x.atr, lim, from, 47
        )
        for passed in from..t { assert signal(x, close[passed], lim, passed) == FLAT }
        assert t > 43 || signal(x, close[t], lim, t) != FLAT
    }
    assert signals > 4 && signals < 20
}

test "costs are taken from each trade" {
    var r = UnitResult.empty()
    let p = Position { side: SHORT, entry_bar: 1, entry: 100.0, stop: 0.0, target: 0.0 }
    r.book(p, 99.0, 2)
    assert r.trades == 1 && r.wins == 1 && r.net == 90.0
    r.book(p, 100.0, 3)
    assert r.trades == 2 && r.wins == 1 && r.net == 80.0
}
