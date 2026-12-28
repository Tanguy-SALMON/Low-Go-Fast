package langbench

import "core:os"
import "core:slice"
import "core:strings"

Series :: struct {
	symbol:     string,
	o, h, l, c: []f64,
}

POW10 := [16]f64{1e0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15}

// Exact decimal parse (SPEC 3): [-]digits[.digits], at most 15 significant digits, f64(m) / 10^k.
parse_decimal :: proc(s: string) -> (v: f64, ok: bool) {
	i := 0
	neg := false
	if i < len(s) && s[i] == '-' {
		neg = true
		i += 1
	}
	m: u64 = 0
	digits, frac := 0, 0
	seen_dot := false
	int_digits := 0
	for ; i < len(s); i += 1 {
		ch := s[i]
		switch {
		case ch >= '0' && ch <= '9':
			m = m * 10 + u64(ch - '0')
			digits += 1
			if seen_dot {frac += 1} else {int_digits += 1}
			if digits > 15 {return 0, false}
		case ch == '.' && !seen_dot:
			seen_dot = true
		case:
			return 0, false
		}
	}
	if int_digits == 0 || (seen_dot && frac == 0) {return 0, false}
	v = f64(m)
	if frac > 0 {v = v / POW10[frac]}
	if neg {v = -v}
	return v, true
}

parse_int :: proc(s: string) -> (v: i64, ok: bool) {
	i := 0
	neg := false
	if len(s) > 0 && s[0] == '-' {
		neg = true
		i = 1
	}
	if i == len(s) || len(s) - i > 18 {return 0, false}
	for ; i < len(s); i += 1 {
		if s[i] < '0' || s[i] > '9' {return 0, false}
		v = v * 10 + i64(s[i] - '0')
	}
	return neg ? -v : v, true
}

parse_file :: proc(symbol: string, data: string) -> (s: Series, err: string) {
	s.symbol = symbol
	o, h, l, c: [dynamic]f64
	prev_ts: i64
	first := true
	rest := data
	for raw in strings.split_lines_iterator(&rest) {
		line := strings.trim_suffix(raw, "\r")
		if len(line) == 0 {continue}
		fields: [6]string
		n := 0
		it := line
		for f in strings.split_iterator(&it, ",") {
			if n == 6 {return s, "wrong field count"}
			fields[n] = f
			n += 1
		}
		if n != 6 || len(fields[5]) == 0 {return s, "wrong field count"}
		ts, ok := parse_int(fields[0])
		if !ok {return s, "bad timestamp"}
		if !first && ts <= prev_ts {return s, "timestamps not increasing"}
		first = false
		prev_ts = ts
		vals: [4]f64
		for j in 0 ..< 4 {
			v, vok := parse_decimal(fields[j + 1])
			if !vok {return s, "bad price"}
			vals[j] = v
		}
		append(&o, vals[0]); append(&h, vals[1]); append(&l, vals[2]); append(&c, vals[3])
	}
	s.o, s.h, s.l, s.c = o[:], h[:], l[:], c[:]
	return s, ""
}

// Every regular *.csv file of dir, sorted by name in byte order (SPEC 3).
load_candles :: proc(dir: string) -> (series: []Series, err: string) {
	infos, derr := os.read_all_directory_by_path(dir, context.allocator)
	if derr != nil {return nil, "cannot list data directory"}
	names: [dynamic]string
	for fi in infos {
		if fi.type == .Regular && strings.has_suffix(fi.name, ".csv") {append(&names, fi.name)}
	}
	slice.sort(names[:]) // string comparison is bytewise
	out := make([]Series, len(names))
	for name, k in names {
		path := strings.concatenate({dir, "/", name})
		data, rerr := os.read_entire_file(path, context.allocator)
		if rerr != nil {return nil, strings.concatenate({"cannot read ", path})}
		s, perr := parse_file(strings.trim_suffix(name, ".csv"), string(data))
		if perr != "" {return nil, strings.concatenate({path, ": ", perr})}
		delete(data)
		out[k] = s
	}
	return out, ""
}
