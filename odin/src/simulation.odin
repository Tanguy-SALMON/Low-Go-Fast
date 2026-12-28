package langbench

// One set per worker, sized for the longest symbol, reused by every unit of that worker.
Scratch :: struct {
	ef, es, a, r, s, hh, ll, w: []f64,
}

scratch_make :: proc(n: int) -> Scratch {
	return Scratch{
		ef = make([]f64, n), es = make([]f64, n), a = make([]f64, n), r = make([]f64, n),
		s = make([]f64, n), hh = make([]f64, n), ll = make([]f64, n), w = make([]f64, 64),
	}
}

Result :: struct {
	trades, wins: int,
	net:          f64,
	hash:         u64,
}

// SPEC 4 then 5: recompute every indicator for this unit, then simulate.
run_unit :: proc(sr: ^Series, st: Setting, sc: ^Scratch) -> Result {
	o, h, l, c := sr.o, sr.h, sr.l, sr.c
	n := len(c)
	ef, es, a, r, s, hh, ll := sc.ef[:n], sc.es[:n], sc.a[:n], sc.r[:n], sc.s[:n], sc.hh[:n], sc.ll[:n]
	ema(ef, c, st.fast)
	ema(es, c, st.slow)
	atr(a, h, l, c)
	rsi(r, c, st.rsi_n)
	slope(s, c, sc.w, st.slope_len)
	channel(hh, ll, h, l, st.brk)

	smin := f64(st.slope_min_c) / 100.0
	rsi_hi_f := f64(st.rsi_hi)
	rsi_lo_f := f64(100 - st.rsi_hi)
	ks := f64(st.kstop_t) / 10.0
	kt := f64(st.ktgt_t) / 10.0
	warm := max(st.slow - 1, st.fast - 1, ATR_N, st.rsi_n, st.slope_len - 1, st.brk)

	res := Result{hash = FNV_OFFSET}
	side, ei := 0, 0
	entry, stop, target := 0.0, 0.0, 0.0
	for t in 0 ..< n {
		if side != 0 {
			px: f64
			hit := true
			if side == 1 {
				switch {
				case o[t] <= stop: px = o[t]
				case l[t] <= stop: px = stop
				case o[t] >= target: px = o[t]
				case h[t] >= target: px = target
				case t - ei + 1 >= st.hold || t == n - 1: px = c[t]
				case: hit = false
				}
			} else {
				switch {
				case o[t] >= stop: px = o[t]
				case h[t] >= stop: px = stop
				case o[t] <= target: px = o[t]
				case l[t] <= target: px = target
				case t - ei + 1 >= st.hold || t == n - 1: px = c[t]
				case: hit = false
				}
			}
			if hit {
				d := side == 1 ? px - entry : entry - px
				q := d / entry
				g := q * 10000.0
				nb := g - 10.0
				res.trades += 1
				if nb > 0.0 {res.wins += 1}
				res.net = res.net + nb
				res.hash = fnv_u64(res.hash, u64(ei))
				res.hash = fnv_u64(res.hash, u64(t))
				res.hash = fnv_byte(res.hash, side == 1 ? 1 : 2)
				side = 0
			}
		}
		if side == 0 && t >= warm && t <= n - 2 && a[t] > 0.0 {
			if ef[t] > es[t] && s[t] > smin && r[t] < rsi_hi_f && c[t] > hh[t] {
				side = 1
			} else if ef[t] < es[t] && s[t] < -smin && r[t] > rsi_lo_f && c[t] < ll[t] {
				side = -1
			}
			if side != 0 {
				ei = t + 1
				entry = o[t + 1]
				ds := ks * a[t]
				dt := kt * a[t]
				if side == 1 {
					stop = entry - ds
					target = entry + dt
				} else {
					stop = entry + ds
					target = entry - dt
				}
			}
		}
	}
	return res
}
