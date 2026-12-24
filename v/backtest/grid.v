module backtest

// Setting is one point of the parameter grid; its `sid` is its index in build_grid().
pub struct Setting {
pub:
	fast        int // EMA fast period
	slow        int // EMA slow period
	slope_len   int // regression window, bars
	slope_min_c int // minimum slope, hundredths of a bps per bar
	brk         int // breakout lookback, bars
	rsi_n       int // RSI period
	rsi_hi      int // RSI ceiling for longs; the floor for shorts is 100 - rsi_hi
	kstop_t     int // stop distance, tenths of ATR
	ktgt_t      int // target distance, tenths of ATR
	hold        int // time exit, bars held
}

// build_grid returns every setting; the first field varies slowest, the last one fastest.
pub fn build_grid() []Setting {
	mut grid := []Setting{cap: 2304}
	for fast in [5, 10, 20] {
		for slow in [50, 100, 200] {
			for slope_len in [20, 40] {
				for slope_min_c in [10, 40] {
					for brk in [20, 40] {
						for rsi_n in [9, 14] {
							for rsi_hi in [70, 80] {
								for kstop_t in [15, 25] {
									for ktgt_t in [20, 40] {
										for hold in [60, 240] {
											grid << Setting{
												fast:        fast
												slow:        slow
												slope_len:   slope_len
												slope_min_c: slope_min_c
												brk:         brk
												rsi_n:       rsi_n
												rsi_hi:      rsi_hi
												kstop_t:     kstop_t
												ktgt_t:      ktgt_t
												hold:        hold
											}
										}
									}
								}
							}
						}
					}
				}
			}
		}
	}
	return grid
}

// warm_up returns the first bar where every indicator of the setting is valid.
fn (s &Setting) warm_up() int {
	mut warm := atr_period
	for first in [s.slow - 1, s.fast - 1, s.rsi_n, s.slope_len - 1, s.brk] {
		if first > warm {
			warm = first
		}
	}
	return warm
}
