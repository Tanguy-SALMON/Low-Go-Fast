module main

import math.bits
import math.unsigned
import os
import strings

const header = 'sid,symbol,fast,slow,slope_len,slope_min_c,brk,rsi_n,rsi_hi,kstop_t,ktgt_t,hold,trades,wins,net_bps,net_bits,hash'
const line_capacity = 128 // bytes reserved per result line

const mantissa_bits = 52
const mantissa_mask = u64(0x000f_ffff_ffff_ffff)
const implicit_bit = u64(0x0010_0000_0000_0000)
const exponent_mask = u64(0x7ff)
const exponent_bias = 1075 // 1023 + 52, for a significand read as an integer
const max_left_shift = 60 // a 67-bit product shifted by this still fits in 128 bits

// format_f64_6 writes `value` with 6 decimals, correctly rounded from its exact binary value,
// ties to even, with a `-` whenever the sign bit is set (SPEC.md section 8.4). It fails on an
// infinity, a NaN or a magnitude above 2^107, which no result can reach.
fn format_f64_6(value f64) !string {
	raw := bits.f64_bits(value)
	sign := if raw >> 63 == 1 { '-' } else { '' }
	raw_exponent := int((raw >> mantissa_bits) & exponent_mask)
	fraction := raw & mantissa_mask
	// Subnormal numbers have no implicit bit and use the exponent of the smallest normal one.
	significand := if raw_exponent == 0 { fraction } else { fraction | implicit_bit }
	exponent := int_max(raw_exponent, 1) - exponent_bias
	// |value| * 10^6 = significand * 5^6 * 2^(exponent + 6)
	hi, lo := bits.mul_64(significand, 15625)
	product := unsigned.uint128_new(lo, hi)
	shift := exponent + 6
	if shift > max_left_shift {
		return error('number too large to format')
	}
	scaled := if shift >= 0 {
		product.lsh(u32(shift))
	} else {
		shift_right_half_even(product, u32(-shift))
	}
	whole, millionths := scaled.quo_rem_64(1_000_000)
	return '${sign}${whole.str()}.${millionths:06}'
}

// shift_right_half_even returns value / 2^count rounded to nearest, ties to even; count >= 1.
fn shift_right_half_even(value unsigned.Uint128, count u32) unsigned.Uint128 {
	if count >= 128 {
		return unsigned.Uint128{} // values here are below 2^67, far under one half
	}
	floor := value.rsh(count)
	rest := value.sub(floor.lsh(count))
	half := unsigned.uint128_from_64(1).lsh(count - 1)
	order := rest.cmp(half)
	round_up := order > 0 || (order == 0 && floor.lo & 1 == 1)
	return if round_up { floor.add_64(1) } else { floor }
}

// format_results returns the text of the results file: the header, then one line per unit.
fn format_results(symbols []Candles, settings []Setting, results []UnitResult) !string {
	mut text := strings.new_builder((results.len + 2) * line_capacity)
	text.writeln(header)
	for i, result in results {
		symbol := symbols[i % symbols.len].name
		write_line(mut text, symbol, settings[i / symbols.len], result)!
	}
	return text.str()
}

// write_line appends the line of one unit.
fn write_line(mut text strings.Builder, symbol string, s Setting, r UnitResult) ! {
	text.write_decimal(i64(s.sid))
	text.write_u8(`,`)
	text.write_string(symbol)
	for number in [s.fast, s.slow, s.slope_len, s.slope_min_c, s.brk, s.rsi_n, s.rsi_hi, s.kstop_t,
		s.ktgt_t, s.hold, r.trades, r.wins] {
		text.write_u8(`,`)
		text.write_decimal(i64(number))
	}
	text.write_u8(`,`)
	text.write_string(format_f64_6(r.net)!)
	text.write_u8(`,`)
	text.write_string(bits.f64_bits(r.net).hex_full())
	text.write_u8(`,`)
	text.writeln(r.hash.hex_full())
}

// write_results writes the results file.
fn write_results(path string, symbols []Candles, settings []Setting, results []UnitResult) ! {
	os.write_file(path, format_results(symbols, settings, results)!)!
}

// Summary adds up all run units, in unit order.
struct Summary {
mut:
	trades i64
	wins   i64
	net    f64
	hash   u64 = fnv_offset
}

// summarize adds the units in order, so the total does not depend on the threads.
fn summarize(results []UnitResult) Summary {
	mut total := Summary{}
	for result in results {
		total.trades += result.trades
		total.wins += result.wins
		total.net = total.net + result.net
		total.hash = fnv_u64(total.hash, result.hash)
	}
	return total
}

// line returns the comparison line of the standard output.
fn (s Summary) line() !string {
	net := format_f64_6(s.net)!
	net_bits := bits.f64_bits(s.net).hex_full()
	return 'trades=${s.trades} wins=${s.wins} net_bps=${net} net_bits=${net_bits} hash=${s.hash.hex_full()}'
}
