#+test
package langbench

import "core:strings"
import "core:testing"

@(test)
test_fixed6_vectors :: proc(t: ^testing.T) {
	cases := []struct {x: f64, want: string}{
		{0.0078125, "0.007812"}, {-0.0078125, "-0.007812"}, {2.5e-7, "0.000000"}, {-2.5e-7, "-0.000000"},
		{5e-7, "0.000000"}, {1.5e-6, "0.000002"}, {123.4567885, "123.456789"}, {-0.0, "-0.000000"},
		{1.0 / 3.0, "0.333333"}, {-9375.958958, "-9375.958958"}, {5e-324, "0.000000"},
	}
	for c in cases {
		got := fixed6(c.x, context.temp_allocator)
		testing.expectf(t, got == c.want, "%v: got %s want %s", c.x, got, c.want)
	}
}

@(test)
test_parse_decimal :: proc(t: ^testing.T) {
	v, ok := parse_decimal("0.1")
	testing.expect(t, ok && v == 0.1)
	v, ok = parse_decimal("-12.5")
	testing.expect(t, ok && v == -12.5)
	v, ok = parse_decimal("42")
	testing.expect(t, ok && v == 42.0)
	v, ok = parse_decimal("0.0000001")
	testing.expect(t, ok && v == 1e-7)
	for bad in ([]string{"", "-", ".5", "1.", "1.2.3", "1e5", "+1", "1,0", "1234567890123456"}) {
		_, ok = parse_decimal(bad)
		testing.expectf(t, !ok, "%q should be refused", bad)
	}
}

@(test)
test_parse_file_errors :: proc(t: ^testing.T) {
	context.allocator = context.temp_allocator
	s, err := parse_file("X", "1,1,2,0.5,1.5,9\r\n\n2,1.5,2,1,1,9\n")
	testing.expect(t, err == "" && len(s.c) == 2 && s.c[0] == 1.5 && s.o[1] == 1.5)
	_, err = parse_file("X", "2,1,1,1,1,1\n1,1,1,1,1,1\n")
	testing.expect(t, err != "")
	_, err = parse_file("X", "1,1,1,1,1\n")
	testing.expect(t, err != "")
	_, err = parse_file("X", "1,1,1,1,1,\n")
	testing.expect(t, err != "")
	_, err = parse_file("X", "1,1,1,1,1,1,1\n")
	testing.expect(t, err != "")
}

@(test)
test_fnv :: proc(t: ^testing.T) {
	testing.expect_value(t, fnv_byte(FNV_OFFSET, 'a'), 0xaf63dc4c8601ec8c)
	testing.expect_value(t, fnv_u64(FNV_OFFSET, 0), 0xa8c7f832281a39c5)
}

@(test)
test_grid :: proc(t: ^testing.T) {
	g := make_grid()
	defer delete(g)
	testing.expect_value(t, g[0], Setting{0, 5, 50, 20, 10, 20, 9, 70, 15, 20, 60})
	testing.expect_value(t, g[1].hold, 240)
	testing.expect_value(t, g[GRID_SIZE - 1], Setting{2303, 20, 200, 40, 40, 40, 14, 80, 25, 40, 240})
	units := make_units(g, 7, 16)
	defer delete(units)
	testing.expect_value(t, len(units), 1008)
	testing.expect_value(t, units[7].setting.sid, 16)
}

@(test)
test_indicators :: proc(t: ^testing.T) {
	c := []f64{1, 2, 3, 4, 5}
	e := make([]f64, 5, context.temp_allocator)
	ema(e, c, 3)
	testing.expect(t, e[2] == 2.0 && e[3] == 3.0 && e[4] == 4.0)
	s := make([]f64, 5, context.temp_allocator)
	w := make([]f64, 8, context.temp_allocator)
	slope(s, c, w, 3) // slope 1 per bar: 10000 / close bps
	// Runtime steps: Odin folds untyped constant expressions exactly, which would round only once.
	bps := proc(close: f64) -> f64 {a := 1.0 / close; return a * 10000.0}
	testing.expect(t, s[2] == bps(3) && s[4] == bps(5))
	h := []f64{5, 7, 6, 9, 1}
	l := []f64{1, 0, 2, 3, 0}
	hh := make([]f64, 5, context.temp_allocator)
	ll := make([]f64, 5, context.temp_allocator)
	channel(hh, ll, h, l, 2)
	testing.expect(t, hh[2] == 7 && ll[2] == 0 && hh[4] == 9 && ll[4] == 2)
	testing.expect(t, rsi_value(0, 0) == 50 && rsi_value(1, 0) == 100 && rsi_value(1, 1) == 50)
}

// First unit of the real data against the first line of expected/step16.txt. Run from odin/.
@(test)
test_first_unit :: proc(t: ^testing.T) {
	context.allocator = context.temp_allocator
	series, err := load_candles("../data")
	if !testing.expect(t, err == "", err) {return}
	testing.expect_value(t, len(series), 7)
	n := 0
	for s in series {n = max(n, len(s.c))}
	sc := scratch_make(n)
	g := make_grid()
	units := []Unit{{g[0], 0}}
	res := []Result{run_unit(&series[0], g[0], &sc)}
	text := format_results(series, units, res)
	want := "0,ADAUSDT,5,50,20,10,20,9,70,15,20,60,889,378,-9375.958958,c0c24ffabf22ab9f,4c9841aff8c054e0\n"
	testing.expect(t, strings.has_suffix(text, want), text)
}
