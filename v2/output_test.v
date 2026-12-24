module main

import math

fn test_spec_formatting_vectors() {
	assert format_f64_6(0.0078125)! == '0.007812'
	assert format_f64_6(-0.0078125)! == '-0.007812'
	assert format_f64_6(2.5e-7)! == '0.000000'
	assert format_f64_6(-2.5e-7)! == '-0.000000'
	assert format_f64_6(5e-7)! == '0.000000'
	assert format_f64_6(1.5e-6)! == '0.000002'
	assert format_f64_6(123.4567885)! == '123.456789'
	assert format_f64_6(math.f64_from_bits(u64(1) << 63))! == '-0.000000'
	assert format_f64_6(1.0 / 3.0)! == '0.333333'
}

fn test_formatting_limits() {
	assert format_f64_6(0.0)! == '0.000000'
	assert format_f64_6(math.f64_from_bits(1))! == '0.000000' // smallest subnormal
	assert format_f64_6(-199531757.0)! == '-199531757.000000'
	assert format_f64_6(1e22)! == '10000000000000000000000.000000'
	if text := format_f64_6(math.inf(1)) {
		assert false, 'infinity was formatted as ${text}'
	}
}

fn test_fnv_reference_values() {
	assert fnv_byte(fnv_offset, `a`) == 0xaf63dc4c8601ec8c // published FNV-1a 64 of "a"
	mut expected := fnv_byte(fnv_offset, 2)
	expected = fnv_byte(expected, 1)
	for _ in 0 .. 6 {
		expected = fnv_byte(expected, 0)
	}
	assert fnv_u64(fnv_offset, 0x0102) == expected
}

fn test_unit_without_trade() {
	setting := build_grid()[0]
	text := format_results([Candles{ name: 'X' }], [setting], [UnitResult{}])!
	assert text == '${header}\n0,X,5,50,20,10,20,9,70,15,20,60,0,0,0.000000,0000000000000000,cbf29ce484222325\n'
}
