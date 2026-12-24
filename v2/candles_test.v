module main

const line_a = '60,0.1902,0.1903,0.1901,-12.5,7\n'

fn parse_error(text string) string {
	parse_candles('X', text.bytes()) or { return err.msg() }
	return ''
}

fn test_candles_are_parsed_exactly() {
	candles := parse_candles('X', '${line_a}\r\n120,1,2.50,3,100000.123456789,0.0\r\n'.bytes())!
	assert candles.opens == [0.1902, 1.0]
	assert candles.highs == [0.1903, 2.5]
	assert candles.lows == [0.1901, 3.0]
	assert candles.closes == [-12.5, 100000.123456789]
}

fn test_last_line_may_miss_its_line_end() {
	assert parse_candles('X', '60,1,1,1,1,1'.bytes())!.closes.len == 1
}

fn test_format_violations_are_errors() {
	assert parse_error('60,1,1,1,1\n') != '' // five fields
	assert parse_error('60,1,1,1,1,1,1\n') != '' // seven fields
	assert parse_error('60,1,1,1,1,\n') != '' // empty volume
	assert parse_error('60,1,1e5,1,1,1\n') != '' // exponent
	assert parse_error('60,1,1.,1,1,1\n') != '' // no digit after the dot
	assert parse_error('60,.5,1,1,1,1\n') != '' // no digit before the dot
	assert parse_error('6x,1,1,1,1,1\n') != '' // bad timestamp
	assert parse_error('60,1234567890123456,1,1,1,1\n') != '' // 16 digits
}

fn test_timestamps_must_increase() {
	assert parse_error(line_a + line_a).contains('line 2')
	assert parse_error('-60,1,1,1,1,1\n0,1,1,1,1,1\n') == ''
	assert parse_error('-60,1,1,1,1,1\n-61,1,1,1,1,1\n') != ''
}
