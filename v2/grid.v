module main

// Setting is one combination of the grid. The unit of each field is in SPEC.md section 6.
struct Setting {
	sid         int
	fast        int
	slow        int
	slope_len   int
	slope_min_c int
	brk         int
	rsi_n       int
	rsi_hi      int
	kstop_t     int
	ktgt_t      int
	hold        int
}

// build_grid returns the 2304 settings; `sid` counts them in loop order.
fn build_grid() []Setting {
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
												sid:         grid.len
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

// select_settings keeps the settings whose sid is a multiple of `step`.
fn select_settings(grid []Setting, step int) []Setting {
	return grid.filter(it.sid % step == 0)
}
