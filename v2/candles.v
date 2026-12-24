module main

import os

const max_digits = 15 // significant digits an f64 always holds exactly (section 3)
const max_ts_digits = 18 // always fits in an i64

// powers_of_ten holds 10^k; all of them are exact f64 values.
const powers_of_ten = [1.0, 10.0, 100.0, 1000.0, 10000.0, 100000.0, 1000000.0, 10000000.0, 100000000.0,
	1000000000.0, 10000000000.0, 100000000000.0, 1000000000000.0, 10000000000000.0, 100000000000000.0,
	1000000000000000.0]!

// Candles holds one symbol, one array per field. It is read-only after loading.
struct Candles {
	name string
mut:
	opens  []f64
	highs  []f64
	lows   []f64
	closes []f64
}

// load_symbols reads every .csv file of `dir`, sorted by file name in byte order.
fn load_symbols(dir string) ![]Candles {
	mut names := os.ls(dir)!.filter(it.ends_with('.csv') && os.is_file(os.join_path(dir, it)))
	if names.len == 0 {
		return error('no .csv file in ${dir}')
	}
	names.sort()
	mut symbols := []Candles{cap: names.len}
	for name in names {
		data := os.read_bytes(os.join_path(dir, name))!
		symbols << parse_candles(name.all_before_last('.csv'), data)!
	}
	return symbols
}

// parse_candles reads the content of one file. Any violation of the format is an error: no
// candle is ever skipped, repaired or invented.
fn parse_candles(name string, data []u8) !Candles {
	lines := data.count(it == `\n`) + 1
	mut candles := Candles{
		name:   name
		opens:  []f64{cap: lines}
		highs:  []f64{cap: lines}
		lows:   []f64{cap: lines}
		closes: []f64{cap: lines}
	}
	mut scanner := Scanner{
		data: data
	}
	mut previous_ts := i64(0)
	for line := 1; !scanner.at_end(); line++ {
		if scanner.skip_line_end() {
			continue // empty line
		}
		ts := scanner.read_candle(mut candles) or {
			return error('${name} line ${line}: ${err.msg()}')
		}
		if candles.closes.len > 1 && ts <= previous_ts {
			return error('${name} line ${line}: timestamp ${ts} does not increase')
		}
		previous_ts = ts
	}
	return candles
}

// Scanner walks over the bytes of a file.
struct Scanner {
	data []u8
mut:
	pos int
}

// at_end tells whether every byte was read.
fn (s &Scanner) at_end() bool {
	return s.pos >= s.data.len
}

// peek returns the next byte, or 0 at the end of the file (0 is never valid in a candle).
fn (s &Scanner) peek() u8 {
	return if s.pos < s.data.len { s.data[s.pos] } else { u8(0) }
}

// accept moves over the next byte when it is `expected`.
fn (mut s Scanner) accept(expected u8) bool {
	if s.pos < s.data.len && s.data[s.pos] == expected {
		s.pos++
		return true
	}
	return false
}

// skip_line_end moves over `\n` or `\r\n`.
fn (mut s Scanner) skip_line_end() bool {
	if s.peek() == `\r` && s.pos + 1 < s.data.len && s.data[s.pos + 1] == `\n` {
		s.pos += 2
		return true
	}
	return s.accept(`\n`)
}

// read_candle reads one line `ts,open,high,low,close,volume`, appends its prices and returns ts.
fn (mut s Scanner) read_candle(mut candles Candles) !i64 {
	ts := s.read_timestamp()!
	s.expect_comma()!
	candles.opens << s.read_decimal()!
	s.expect_comma()!
	candles.highs << s.read_decimal()!
	s.expect_comma()!
	candles.lows << s.read_decimal()!
	s.expect_comma()!
	candles.closes << s.read_decimal()!
	s.expect_comma()!
	s.skip_volume()!
	return ts
}

// expect_comma moves over a field separator.
fn (mut s Scanner) expect_comma() ! {
	if !s.accept(`,`) {
		return error('expected a comma after a field')
	}
}

// read_timestamp reads a signed decimal integer.
fn (mut s Scanner) read_timestamp() !i64 {
	negative := s.accept(`-`)
	start := s.pos
	mut value := i64(0)
	for s.peek().is_digit() {
		value = value * 10 + i64(s.data[s.pos] - `0`)
		s.pos++
		if s.pos - start > max_ts_digits {
			return error('timestamp too long')
		}
	}
	if s.pos == start {
		return error('bad timestamp')
	}
	return if negative { -value } else { value }
}

// read_decimal reads `[-]digits[.digits]` exactly: all digits as one integer, then one division
// by a power of ten, which gives the correctly rounded f64.
fn (mut s Scanner) read_decimal() !f64 {
	negative := s.accept(`-`)
	mut digits := s.read_digits(0)!
	mut decimals := 0
	if s.accept(`.`) {
		start := s.pos
		digits = s.read_digits(digits)!
		decimals = s.pos - start
		if decimals > max_digits {
			return error('more than ${max_digits} decimals')
		}
	}
	mut value := f64(digits)
	if decimals > 0 {
		value = value / powers_of_ten[decimals]
	}
	return if negative { -value } else { value }
}

// read_digits appends one or more digits to `initial`, limited to 15 significant digits.
fn (mut s Scanner) read_digits(initial u64) !u64 {
	limit := u64(1_000_000_000_000_000) // 10^15: the first integer with 16 digits
	start := s.pos
	mut value := initial
	for s.peek().is_digit() {
		value = value * 10 + u64(s.data[s.pos] - `0`)
		if value >= limit {
			return error('more than ${max_digits} significant digits')
		}
		s.pos++
	}
	if s.pos == start {
		return error('bad number')
	}
	return value
}

// skip_volume checks that the last field is present, then moves to the next line.
fn (mut s Scanner) skip_volume() ! {
	start := s.pos
	for !s.at_end() && s.peek() !in [`\n`, `\r`, `,`] {
		s.pos++
	}
	if s.pos == start {
		return error('empty volume')
	}
	if !s.at_end() && !s.skip_line_end() {
		return error('unexpected character after the volume')
	}
}
