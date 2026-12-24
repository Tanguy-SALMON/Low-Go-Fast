module backtest

import math
import math.bits
import strings

const header = 'sid,symbol,fast,slow,slope_len,slope_min_c,brk,rsi_n,rsi_hi,kstop_t,ktgt_t,hold,trades,wins,net_bps,net_bits,hash'

// Rough size of one results line, to size the output buffer.
const line_size = 110

// format_fixed6 accepts magnitudes below 2^43, so that x * 10^6 fits in 63 bits.
const fixed6_limit = 8796093022208.0

// Totals sums the results of all run units.
pub struct Totals {
pub mut:
	trades int
	wins   int
	net    f64
	hash   u64 = fnv_offset
}

// sum_results adds the units in order and hashes their hashes.
pub fn sum_results(results []UnitResult) Totals {
	mut totals := Totals{}
	for r in results {
		totals.trades += r.trades
		totals.wins += r.wins
		totals.net = totals.net + r.net
		totals.hash = fnv_u64(totals.hash, r.hash)
	}
	return totals
}

// format_results returns the content of the results file: a header, then one line per unit.
pub fn format_results(series []Series, settings []Setting, units []Unit, results []UnitResult) !string {
	mut out := strings.new_builder((units.len + 1) * line_size)
	out.write_string(header)
	out.write_u8(`\n`)
	for i, unit in units {
		s := settings[unit.sid]
		r := results[i]
		out.write_decimal(unit.sid)
		out.write_u8(`,`)
		out.write_string(series[unit.symbol].symbol)
		for value in [s.fast, s.slow, s.slope_len, s.slope_min_c, s.brk, s.rsi_n, s.rsi_hi, s.kstop_t,
			s.ktgt_t, s.hold, r.trades, r.wins] {
			out.write_u8(`,`)
			out.write_decimal(value)
		}
		out.write_u8(`,`)
		out.write_string(format_fixed6(r.net)!)
		out.write_u8(`,`)
		out.write_string(f64_hex(r.net))
		out.write_u8(`,`)
		out.write_string(hex16(r.hash))
		out.write_u8(`\n`)
	}
	return out.str()
}

// hex16 formats `value` as 16 lowercase hexadecimal digits.
pub fn hex16(value u64) string {
	return '${value:016x}'
}

// f64_hex formats the IEEE-754 bits of `x` as 16 lowercase hexadecimal digits.
pub fn f64_hex(x f64) string {
	return hex16(math.f64_bits(x))
}

// format_fixed6 formats the exact binary value of `x` with 6 decimals, rounded once, half to
// even. The sign bit is always shown, so -0.0 gives -0.000000. It is an error when `x` is not
// finite or its magnitude is 2^43 or more.
pub fn format_fixed6(x f64) !string {
	raw := math.f64_bits(x)
	sign := if raw >> 63 == 1 { '-' } else { '' }
	magnitude := math.f64_from_bits(raw & ~(u64(1) << 63))
	if !(magnitude < fixed6_limit) {
		return error('cannot format ${x} with 6 decimals: out of range')
	}
	scaled := scale_micro(raw)
	return '${sign}${scaled / 1000000}.${scaled % 1000000:06}'
}

// scale_micro returns |x| * 10^6 rounded half to even, for the f64 bits of an |x| < 2^43.
fn scale_micro(raw u64) u64 {
	// |x| = significand * 2^exponent; subnormals have no implicit bit.
	biased := int((raw >> 52) & 0x7ff)
	fraction := raw & ((u64(1) << 52) - 1)
	significand := if biased == 0 { fraction } else { fraction | (u64(1) << 52) }
	exponent := if biased == 0 { -1074 } else { biased - 1075 }
	// |x| * 10^6 = significand * 15625 * 2^(exponent + 6); |x| < 2^43 makes the shift >= 4.
	high, low := bits.mul_64(significand, 15625)
	shift := -(exponent + 6)
	// Keep one extra bit (the half); `rest` tells whether anything below it was lost.
	doubled, rest := shift_right_128(high, low, shift - 1)
	quotient := doubled >> 1
	round_up := doubled & 1 == 1 && (rest || quotient & 1 == 1)
	return if round_up { quotient + 1 } else { quotient }
}

// shift_right_128 shifts high:low right by `count` >= 1 bits. It returns the low 64 bits of the
// result and whether a set bit was shifted out.
fn shift_right_128(high u64, low u64, count int) (u64, bool) {
	if count >= 128 {
		return 0, high | low != 0
	}
	if count > 64 {
		lost := high & ((u64(1) << (count - 64)) - 1)
		return high >> (count - 64), lost | low != 0
	}
	if count == 64 {
		return high, low != 0
	}
	lost := low & ((u64(1) << count) - 1)
	return (high << (64 - count)) | (low >> count), lost != 0
}
