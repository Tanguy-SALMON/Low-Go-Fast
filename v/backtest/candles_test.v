module backtest

fn price(text string) !f64 {
	return parse_price(text, 0, text.len)
}

fn test_parse_price_is_exact() {
	assert price('0.1902')! == 0.1902
	assert price('78151.78')! == 78151.78
	assert price('100')! == 100.0
	assert price('-2.5')! == -2.5
	assert price('0.000001')! == 0.000001
	assert price('123456789012345')! == 123456789012345.0
	assert price('0')! == 0.0
}

fn test_parse_price_rejects_bad_text() {
	for text in ['', '-', '.', '1.', '.5', '1e5', '+1', '1.2.3', ' 1', '1234567890123456', '--1',
		'0.0000000000000001'] {
		if value := price(text) {
			assert false, 'accepted "${text}" as ${value}'
		}
	}
}

fn test_parse_int() {
	assert parse_int('1793795100', 0, 10)! == 1793795100
	assert parse_int('-42', 0, 3)! == -42
	for text in ['', '-', '1.0', '+1', '1234567890123456789'] {
		if value := parse_int(text, 0, text.len) {
			assert false, 'accepted "${text}" as ${value}'
		}
	}
}

fn test_parse_series_accepts_crlf_blank_lines_and_missing_last_newline() {
	series := parse_series('X', '60,1,3,0.5,2,10\r\n\n120,2,4,1.5,3,x')!
	assert series.symbol == 'X'
	assert series.len() == 2
	assert series.ts == [i64(60), 120]
	assert series.open == [1.0, 2.0]
	assert series.high == [3.0, 4.0]
	assert series.low == [0.5, 1.5]
	assert series.close == [2.0, 3.0]
}

fn test_parse_series_rejects_bad_lines() {
	for text in ['60,1,1,1,1', '60,1,1,1,1,1,1', '60,1,1,1,1,', '60,1,a,1,1,1', '60,1,,1,1,1',
		'60,1,1,1,1,1\n60,1,1,1,1,1', '60,1,1,1,1,1\n0,1,1,1,1,1'] {
		if _ := parse_series('X', text) {
			assert false, 'accepted "${text}"'
		}
	}
}

fn test_parse_series_error_names_the_line() {
	parse_series('X', '60,1,1,1,1,1\n120,1,1,oops,1,1\n') or {
		assert err.msg() == 'X line 2: bad price "oops"'
		return
	}
	assert false
}
