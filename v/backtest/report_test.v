module backtest

import math

fn test_format_fixed6_spec_vectors() {
	assert format_fixed6(0.0078125)! == '0.007812'
	assert format_fixed6(-0.0078125)! == '-0.007812'
	assert format_fixed6(2.5e-7)! == '0.000000'
	assert format_fixed6(-2.5e-7)! == '-0.000000'
	assert format_fixed6(5e-7)! == '0.000000'
	assert format_fixed6(1.5e-6)! == '0.000002'
	assert format_fixed6(123.4567885)! == '123.456789'
	assert format_fixed6(math.f64_from_bits(u64(1) << 63))! == '-0.000000'
	assert format_fixed6(1.0 / 3.0)! == '0.333333'
}

fn test_format_fixed6_other_values() {
	assert format_fixed6(0.0)! == '0.000000'
	assert format_fixed6(1.0)! == '1.000000'
	assert format_fixed6(-9999.9999999)! == '-10000.000000'
	assert format_fixed6(0.0234375)! == '0.023438' // tie, odd quotient rounds up
	assert format_fixed6(5e-324)! == '0.000000' // smallest subnormal
	assert format_fixed6(8796093022207.5)! == '8796093022207.500000'
}

fn test_format_fixed6_rejects_out_of_range_values() {
	for x in [fixed6_limit, -1e300, math.inf(1), math.nan()] {
		if text := format_fixed6(x) {
			assert false, 'formatted ${x} as ${text}'
		}
	}
}

fn test_shift_right_128() {
	check := fn (high u64, low u64, count int, value u64, lost bool) {
		got_value, got_lost := shift_right_128(high, low, count)
		assert got_value == value
		assert got_lost == lost
	}
	check(1, 0, 1, u64(1) << 63, false)
	check(1, 1, 4, u64(1) << 60, true)
	check(3, 0, 64, 3, false)
	check(3, 1, 64, 3, true)
	check(3, 0, 65, 1, true)
	check(2, 0, 65, 1, false)
	check(1, 0, 1000, 0, true)
}

fn test_hex_is_zero_padded_lowercase() {
	assert hex16(0xabc) == '0000000000000abc'
	assert hex16(fnv_offset) == 'cbf29ce484222325'
	assert f64_hex(1.0) == '3ff0000000000000'
	assert f64_hex(-2.0) == 'c000000000000000'
}

fn test_format_results_line() {
	series := [Series{
		symbol: 'ADAUSDT'
	}]
	results := [UnitResult{
		trades: 889
		wins:   378
		net:    math.f64_from_bits(0xc0c24ffabf22ab9f)
		hash:   0x4c9841aff8c054e0
	}]
	text := format_results(series, build_grid(), [Unit{0, 0}], results)!
	assert text == header +
		'\n0,ADAUSDT,5,50,20,10,20,9,70,15,20,60,889,378,-9375.958958,c0c24ffabf22ab9f,4c9841aff8c054e0\n'
}
