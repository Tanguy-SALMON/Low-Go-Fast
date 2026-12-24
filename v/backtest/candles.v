module backtest

import os

// Number of comma-separated fields of a candle line: ts,open,high,low,close,volume.
const field_count = 6

// A price has at most this many significant digits, so its digits are exact in an f64.
const max_price_digits = 15

// A timestamp has at most this many digits, so it cannot overflow an i64.
const max_int_digits = 18

// Exact powers of ten, indexed by the number of digits after the decimal point.
const pow10 = [1.0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14,
	1e15]

// Series holds the candles of one symbol as parallel arrays (one entry per bar).
pub struct Series {
pub:
	symbol string
pub mut:
	ts    []i64
	open  []f64
	high  []f64
	low   []f64
	close []f64
}

// len returns the number of bars.
pub fn (s &Series) len() int {
	return s.close.len
}

// load_dir reads every regular `*.csv` file of `dir`, sorted by file name in byte order.
pub fn load_dir(dir string) ![]Series {
	mut names := os.ls(dir)!.filter(it.ends_with('.csv') && os.is_file(os.join_path(dir, it)))
	if names.len == 0 {
		return error('no .csv file in ${dir}')
	}
	names.sort()
	mut all := []Series{cap: names.len}
	for name in names {
		text := os.read_file(os.join_path(dir, name))!
		all << parse_series(name.all_before_last('.csv'), text)!
	}
	return all
}

// parse_series parses the content of one candle file. Any malformed line or non-increasing
// timestamp is an error that names the symbol and the 1-based line.
pub fn parse_series(symbol string, text string) !Series {
	line_estimate := text.count('\n') + 1
	mut series := Series{
		symbol: symbol
		ts:     []i64{cap: line_estimate}
		open:   []f64{cap: line_estimate}
		high:   []f64{cap: line_estimate}
		low:    []f64{cap: line_estimate}
		close:  []f64{cap: line_estimate}
	}
	mut line_number := 0
	mut start := 0
	for start < text.len {
		mut end := start
		for end < text.len && text[end] != `\n` {
			end++
		}
		line_number++
		stop := if end > start && text[end - 1] == `\r` { end - 1 } else { end }
		if stop > start {
			series.add_line(text, start, stop) or {
				return error('${symbol} line ${line_number}: ${err}')
			}
		}
		start = end + 1
	}
	return series
}

// add_line parses the candle in `text[start..end]` and appends it.
fn (mut s Series) add_line(text string, start int, end int) ! {
	// commas[f] is the end of field f; the end of the line closes the last field.
	mut commas := [field_count]int{}
	mut fields := 0
	for i in start .. end {
		if text[i] == `,` {
			if fields == field_count - 1 {
				return error('more than ${field_count} fields')
			}
			commas[fields] = i
			fields++
		}
	}
	if fields != field_count - 1 {
		return error('expected ${field_count} fields, got ${fields + 1}')
	}
	ts := parse_int(text, start, commas[0])!
	if s.ts.len > 0 && ts <= s.ts.last() {
		return error('timestamp ${ts} is not after ${s.ts.last()}')
	}
	open := parse_price(text, commas[0] + 1, commas[1])!
	high := parse_price(text, commas[1] + 1, commas[2])!
	low := parse_price(text, commas[2] + 1, commas[3])!
	close := parse_price(text, commas[3] + 1, commas[4])!
	if commas[4] + 1 == end {
		return error('empty volume')
	}
	s.ts << ts
	s.open << open
	s.high << high
	s.low << low
	s.close << close
}

// parse_int parses the signed decimal integer in `text[start..end]`.
fn parse_int(text string, start int, end int) !i64 {
	negative := start < end && text[start] == `-`
	first := if negative { start + 1 } else { start }
	if first >= end || end - first > max_int_digits {
		return error('bad integer "${text[start..end]}"')
	}
	mut value := i64(0)
	for i in first .. end {
		if !text[i].is_digit() {
			return error('bad integer "${text[start..end]}"')
		}
		value = value * 10 + i64(text[i] - `0`)
	}
	return if negative { -value } else { value }
}

// parse_price parses the decimal `[-]digits[.digits]` in `text[start..end]` exactly: the digits
// form an integer below 10^15, divided once by an exact power of ten, which gives the correctly
// rounded f64.
fn parse_price(text string, start int, end int) !f64 {
	negative := start < end && text[start] == `-`
	first := if negative { start + 1 } else { start }
	mut mantissa := i64(0)
	mut significant := 0 // digits from the first non-zero one
	mut dot := -1
	for i in first .. end {
		c := text[i]
		if c == `.` && dot < 0 {
			dot = i
			continue
		}
		if !c.is_digit() {
			return error('bad price "${text[start..end]}"')
		}
		if significant > 0 || c != `0` {
			significant++
		}
		if significant > max_price_digits {
			return error('more than ${max_price_digits} digits in price "${text[start..end]}"')
		}
		mantissa = mantissa * 10 + i64(c - `0`)
	}
	// There must be a digit before the dot, and one after it when there is a dot.
	if first >= end || dot == first || dot == end - 1 {
		return error('bad price "${text[start..end]}"')
	}
	decimals := if dot < 0 { 0 } else { end - dot - 1 }
	if decimals >= pow10.len {
		return error('too many decimals in price "${text[start..end]}"')
	}
	mut value := f64(mantissa)
	if decimals > 0 {
		value = value / pow10[decimals]
	}
	return if negative { -value } else { value }
}
