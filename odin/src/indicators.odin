package langbench

// SPEC 4. Each proc fills dst from its first valid index on; earlier entries are left as they are and never read.
// Every line is one f64 operation, in the order of the spec.

ema :: proc(dst, c: []f64, n: int) {
	s := 0.0
	for i in 0 ..< n {s = s + c[i]}
	dst[n - 1] = s / f64(n)
	alpha := 2.0 / f64(n + 1)
	for i in n ..< len(c) {
		d := c[i] - dst[i - 1]
		m := alpha * d
		dst[i] = dst[i - 1] + m
	}
}

ATR_N :: 14

true_range :: #force_inline proc(h, l, c: []f64, i: int) -> f64 {
	r := h[i] - l[i]
	a := abs(h[i] - c[i - 1])
	b := abs(l[i] - c[i - 1])
	m := r
	if a > m {m = a}
	if b > m {m = b}
	return m
}

atr :: proc(dst, h, l, c: []f64) {
	s := 0.0
	for i in 1 ..= ATR_N {s = s + true_range(h, l, c, i)}
	dst[ATR_N] = s / 14.0
	for i in ATR_N + 1 ..< len(c) {
		p := dst[i - 1] * 13.0
		q := p + true_range(h, l, c, i)
		dst[i] = q / 14.0
	}
}

rsi_value :: #force_inline proc(ag, al: f64) -> f64 {
	if al == 0.0 {return ag == 0.0 ? 50.0 : 100.0}
	rs := ag / al
	d := 1.0 + rs
	f := 100.0 / d
	return 100.0 - f
}

rsi :: proc(dst, c: []f64, n: int) {
	sg, sl := 0.0, 0.0
	for i in 1 ..= n {
		d := c[i] - c[i - 1]
		if d > 0.0 {sg = sg + d}
		if d < 0.0 {sl = sl + -d}
	}
	nf := f64(n)
	n1 := f64(n - 1)
	ag := sg / nf
	al := sl / nf
	dst[n] = rsi_value(ag, al)
	for i in n + 1 ..< len(c) {
		d := c[i] - c[i - 1]
		g := d > 0.0 ? d : 0.0
		lo := d < 0.0 ? -d : 0.0
		pg := ag * n1
		qg := pg + g
		ag = qg / nf
		pl := al * n1
		ql := pl + lo
		al = ql / nf
		dst[i] = rsi_value(ag, al)
	}
}

// Linear-regression slope in bps of the close per bar, computed directly (O(len) per bar).
// w is scratch of at least len entries.
slope :: proc(dst, c, w: []f64, length: int) {
	half := f64(length - 1) / 2.0
	for j in 0 ..< length {w[j] = f64(j) - half}
	sxx := f64(length * (length * length - 1)) / 12.0
	for i in length - 1 ..< len(c) {
		base := i - length + 1
		acc := 0.0
		for j in 0 ..< length {
			p := w[j] * c[base + j]
			acc = acc + p
		}
		s := acc / sxx
		a := s / c[i]
		dst[i] = a * 10000.0
	}
}

// Highest high and lowest low of the b bars before i, scanned directly (O(b) per bar).
channel :: proc(hh, ll, h, l: []f64, b: int) {
	for i in b ..< len(h) {
		hi := h[i - b]
		lo := l[i - b]
		for j in i - b + 1 ..< i {
			if h[j] > hi {hi = h[j]}
			if l[j] < lo {lo = l[j]}
		}
		hh[i] = hi
		ll[i] = lo
	}
}
