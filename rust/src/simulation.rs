//! Bar-by-bar simulation of one setting on one symbol (SPEC section 5).

use crate::candles::Candles;
use crate::fnv::Fnv1a;
use crate::grid::Setting;
use crate::indicators::{ATR_PERIOD, Indicators};

/// Round-trip cost: 3 bps fee and 2 bps slippage per side.
const COST_BPS: f64 = 10.0;

/// Result of one unit.
#[derive(Debug, Clone, Copy, Default, PartialEq)]
pub struct UnitResult {
    /// Number of closed trades.
    pub trades: u32,
    /// Trades with a positive net result.
    pub wins: u32,
    /// Sum of the net results, in bps.
    pub net: f64,
    /// Hash of the trade list.
    pub hash: u64,
}

/// Direction of a position.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Side {
    Long,
    Short,
}

/// An open position.
#[derive(Debug, Clone, Copy)]
struct Position {
    side: Side,
    /// Bar of the entry fill (at its open).
    entry_bar: usize,
    entry: f64,
    stop: f64,
    target: f64,
}

/// Thresholds of a setting converted to `f64`.
struct Rules {
    warm_up: usize,
    slope_min: f64,
    rsi_high: f64,
    rsi_low: f64,
    stop_atr: f64,
    target_atr: f64,
    hold: usize,
}

impl Rules {
    fn new(setting: &Setting) -> Self {
        let warm_up = (setting.slow - 1)
            .max(setting.fast - 1)
            .max(ATR_PERIOD)
            .max(setting.rsi_n)
            .max(setting.slope_len - 1)
            .max(setting.brk);
        Self {
            warm_up: warm_up as usize,
            slope_min: f64::from(setting.slope_min_c) / 100.0,
            rsi_high: f64::from(setting.rsi_hi),
            rsi_low: f64::from(100 - setting.rsi_hi),
            stop_atr: f64::from(setting.kstop_t) / 10.0,
            target_atr: f64::from(setting.ktgt_t) / 10.0,
            hold: setting.hold as usize,
        }
    }

    /// Direction signalled by the close of bar `t`, if any; uses bars up to `t` only.
    fn signal(&self, candles: &Candles, indicators: &Indicators, t: usize) -> Option<Side> {
        let (fast, slow) = (indicators.ema_fast[t], indicators.ema_slow[t]);
        let (slope, rsi) = (indicators.slope[t], indicators.rsi[t]);
        let close = candles.close[t];
        if fast > slow
            && slope > self.slope_min
            && rsi < self.rsi_high
            && close > indicators.highest[t]
        {
            Some(Side::Long)
        } else if fast < slow
            && slope < -self.slope_min
            && rsi > self.rsi_low
            && close < indicators.lowest[t]
        {
            Some(Side::Short)
        } else {
            None
        }
    }

    /// Position filled at `entry`, the open of `entry_bar`, with exits scaled by the ATR of the signal bar.
    fn open(&self, side: Side, entry_bar: usize, entry: f64, atr: f64) -> Position {
        let stop_distance = self.stop_atr * atr;
        let target_distance = self.target_atr * atr;
        let (stop, target) = match side {
            Side::Long => (entry - stop_distance, entry + target_distance),
            Side::Short => (entry + stop_distance, entry - target_distance),
        };
        Position {
            side,
            entry_bar,
            entry,
            stop,
            target,
        }
    }
}

impl Position {
    /// Exit price on bar `t`, or `None` to keep the position. The stop is checked before the target.
    fn exit_price(&self, candles: &Candles, t: usize, hold: usize) -> Option<f64> {
        let (open, high, low) = (candles.open[t], candles.high[t], candles.low[t]);
        let (stop_gap, stop_touch, target_gap, target_touch) = match self.side {
            Side::Long => (
                open <= self.stop,
                low <= self.stop,
                open >= self.target,
                high >= self.target,
            ),
            Side::Short => (
                open >= self.stop,
                high >= self.stop,
                open <= self.target,
                low <= self.target,
            ),
        };
        if stop_gap {
            Some(open)
        } else if stop_touch {
            Some(self.stop)
        } else if target_gap {
            Some(open)
        } else if target_touch {
            Some(self.target)
        } else if t - self.entry_bar + 1 >= hold || t + 1 == candles.len() {
            Some(candles.close[t])
        } else {
            None
        }
    }

    /// Net result in bps of closing at `price`, costs included.
    fn net_bps(&self, price: f64) -> f64 {
        let difference = match self.side {
            Side::Long => price - self.entry,
            Side::Short => self.entry - price,
        };
        let relative = difference / self.entry;
        let gross = relative * 10_000.0;
        gross - COST_BPS
    }

    /// Feeds the trade closed on `exit_bar` to the hash of the unit.
    fn hash_trade(&self, exit_bar: usize, hash: &mut Fnv1a) {
        hash.write_u64(self.entry_bar as u64);
        hash.write_u64(exit_bar as u64);
        hash.write_u8(match self.side {
            Side::Long => 1,
            Side::Short => 2,
        });
    }
}

/// Runs one unit; `indicators` must have been computed for the same candles and setting.
pub fn simulate(candles: &Candles, setting: &Setting, indicators: &Indicators) -> UnitResult {
    let rules = Rules::new(setting);
    let bars = candles.len();
    let mut result = UnitResult::default();
    let mut hash = Fnv1a::new();
    let mut position: Option<Position> = None;
    for t in 0..bars {
        // Step 1: manage the open position on this bar.
        if let Some(open) = position
            && let Some(price) = open.exit_price(candles, t, rules.hold)
        {
            let net = open.net_bps(price);
            result.trades += 1;
            result.wins += u32::from(net > 0.0);
            result.net += net;
            open.hash_trade(t, &mut hash);
            position = None;
        }
        // Step 2: signal on the close of this bar, filled at the next open.
        if position.is_none()
            && t >= rules.warm_up
            && t + 1 < bars
            && indicators.atr[t] > 0.0
            && let Some(side) = rules.signal(candles, indicators, t)
        {
            position = Some(rules.open(side, t + 1, candles.open[t + 1], indicators.atr[t]));
        }
    }
    result.hash = hash.finish();
    result
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Two quiet bars; the second one is replaced by `bar` (open, high, low, close), a third one follows.
    fn candles(bar: [f64; 4]) -> Candles {
        Candles {
            symbol: "X".to_owned(),
            open: vec![100.0, bar[0], 100.0],
            high: vec![100.0, bar[1], 100.0],
            low: vec![100.0, bar[2], 100.0],
            close: vec![100.0, bar[3], 100.0],
        }
    }

    fn position(side: Side) -> Position {
        let rules = Rules::new(&crate::grid::settings(1)[0]);
        rules.open(side, 0, 100.0, 2.0)
    }

    #[test]
    fn exits_of_a_long() {
        let long = position(Side::Long);
        assert_eq!((long.stop, long.target), (97.0, 104.0));
        let exit = |bar| long.exit_price(&candles(bar), 1, 60);
        assert_eq!(exit([96.0, 105.0, 95.0, 100.0]), Some(96.0), "stop gap");
        assert_eq!(exit([100.0, 105.0, 97.0, 100.0]), Some(97.0), "stop first");
        assert_eq!(exit([105.0, 106.0, 104.0, 105.0]), Some(105.0), "target gap");
        assert_eq!(exit([100.0, 104.0, 99.0, 100.0]), Some(104.0), "target touch");
        assert_eq!(exit([100.0, 101.0, 99.0, 100.5]), None, "kept");
    }

    #[test]
    fn exits_of_a_short() {
        let short = position(Side::Short);
        assert_eq!((short.stop, short.target), (103.0, 96.0));
        let exit = |bar| short.exit_price(&candles(bar), 1, 60);
        assert_eq!(exit([104.0, 105.0, 95.0, 100.0]), Some(104.0), "stop gap");
        assert_eq!(exit([100.0, 103.0, 95.0, 100.0]), Some(103.0), "stop first");
        assert_eq!(exit([95.0, 96.0, 94.0, 95.0]), Some(95.0), "target gap");
        assert_eq!(exit([100.0, 101.0, 96.0, 100.0]), Some(96.0), "target touch");
    }

    #[test]
    fn time_and_end_exits() {
        let long = position(Side::Long);
        let bars = candles([100.0, 101.0, 99.0, 100.5]);
        assert_eq!(long.exit_price(&bars, 1, 2), Some(100.5), "second bar held");
        assert_eq!(long.exit_price(&bars, 1, 3), None);
        assert_eq!(long.exit_price(&bars, 2, 60), Some(100.0), "last bar");
    }

    #[test]
    fn net_includes_costs() {
        assert_eq!(position(Side::Long).net_bps(101.0), 90.0);
        assert_eq!(position(Side::Short).net_bps(101.0), -110.0);
    }

    #[test]
    fn no_trade_gives_the_offset_hash() {
        let bars = candles([100.0; 4]);
        let setting = crate::grid::settings(1)[0];
        let mut indicators = Indicators::default();
        indicators.compute(&bars, &setting);
        let result = simulate(&bars, &setting, &indicators);
        assert_eq!((result.trades, result.hash), (0, 0xcbf2_9ce4_8422_2325));
    }
}
