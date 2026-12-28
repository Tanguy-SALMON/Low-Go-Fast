package langbench

import "core:strings"

HEADER :: "sid,symbol,fast,slow,slope_len,slope_min_c,brk,rsi_n,rsi_hi,kstop_t,ktgt_t,hold,trades,wins,net_bps,net_bits,hash\n"

write_hex16 :: proc(b: ^strings.Builder, v: u64) {
	hex := "0123456789abcdef"
	for i := 60; i >= 0; i -= 4 {
		strings.write_byte(b, hex[(v >> uint(i)) & 0xf])
	}
}

write_u128 :: proc(b: ^strings.Builder, v: u128, width: int) {
	buf: [40]u8
	n := 0
	v := v
	for v > 0 || n < width || n == 0 {
		buf[n] = u8('0' + v % 10)
		v /= 10
		n += 1
	}
	for i := n - 1; i >= 0; i -= 1 {strings.write_byte(b, buf[i])}
}

// SPEC 8.4: the exact binary value correctly rounded to 6 decimals, ties to even, with integers only.
// shortcut: assumes finite |x| < 2^61 (net is a few million at most); NaN, inf and huge values print wrong digits.
write_fixed6 :: proc(b: ^strings.Builder, x: f64) {
	bits := transmute(u64)x
	if bits >> 63 != 0 {strings.write_byte(b, '-')}
	ex := int((bits >> 52) & 0x7ff)
	m := bits & (1 << 52 - 1)
	e: int
	if ex == 0 {
		e = -1074
	} else {
		m |= 1 << 52
		e = ex - 1075
	}
	p := u128(m) * 15625 // |x| * 10^6 = p * 2^(e+6)
	sh := e + 6
	q: u128
	if sh >= 0 {
		q = p << uint(sh)
	} else if -sh > 120 {
		q = 0 // p < 2^67, so the value is far below one half
	} else {
		r := uint(-sh)
		q = p >> r
		rem := p & (u128(1) << r - 1)
		half := u128(1) << (r - 1)
		if rem > half || (rem == half && q & 1 == 1) {q += 1}
	}
	write_u128(b, q / 1_000_000, 1)
	strings.write_byte(b, '.')
	write_u128(b, q % 1_000_000, 6)
}

fixed6 :: proc(x: f64, allocator := context.allocator) -> string {
	b := strings.builder_make(allocator)
	write_fixed6(&b, x)
	return strings.to_string(b)
}

// The whole results file, in unit order.
format_results :: proc(series: []Series, units: []Unit, results: []Result) -> string {
	b := strings.builder_make_len_cap(0, 120 * (len(units) + 1))
	strings.write_string(&b, HEADER)
	for u, i in units {
		st := u.setting
		for v, j in ([]int{st.sid, -1, st.fast, st.slow, st.slope_len, st.slope_min_c, st.brk, st.rsi_n, st.rsi_hi, st.kstop_t, st.ktgt_t, st.hold}) {
			if j == 1 {
				strings.write_string(&b, series[u.k].symbol)
			} else {
				strings.write_int(&b, v)
			}
			strings.write_byte(&b, ',')
		}
		r := results[i]
		strings.write_int(&b, r.trades)
		strings.write_byte(&b, ',')
		strings.write_int(&b, r.wins)
		strings.write_byte(&b, ',')
		write_fixed6(&b, r.net)
		strings.write_byte(&b, ',')
		write_hex16(&b, transmute(u64)r.net)
		strings.write_byte(&b, ',')
		write_hex16(&b, r.hash)
		strings.write_byte(&b, '\n')
	}
	return strings.to_string(b)
}

Totals :: struct {
	trades, wins: int,
	net:          f64,
	hash:         u64,
}

// SPEC 8.2 line 3: sums in unit order, unit hashes fed to FNV-1a as 8 bytes little-endian.
totals :: proc(results: []Result) -> Totals {
	t := Totals{hash = FNV_OFFSET}
	for r in results {
		t.trades += r.trades
		t.wins += r.wins
		t.net = t.net + r.net
		t.hash = fnv_u64(t.hash, r.hash)
	}
	return t
}
