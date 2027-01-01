//! Loading and exact parsing of the candle files.

use std.fs
use std.str

const NEWLINE: i64 = 10
const RETURN: i64 = 13
const COMMA: i64 = 44
const MINUS: i64 = 45
const DOT: i64 = 46
const ZERO: i64 = 48
const MAX_DIGITS: i64 = 15

/// All candles of one symbol, one column per field the strategy reads.
pub struct Candles {
    pub symbol: str,
    pub open: Vec[f64],
    pub high: Vec[f64],
    pub low: Vec[f64],
    pub close: Vec[f64],
}

impl Candles {
    /// Number of candles.
    pub fn len(self) -> i64 {
        self.close.len()
    }
}

fn is_digit(byte: i64) -> bool {
    byte >= ZERO && byte <= ZERO + 9
}

/// Parses `data[start..end]` as `[-]digits`, at most 15 digits.
fn parse_integer(data: Bytes, start: i64, end: i64) -> i64 throws str {
    let negative = start < end && data[start] == MINUS
    let first = if negative { start + 1 } else { start }
    check end > first && end - first <= MAX_DIGITS else throw "bad integer"
    var value: i64 = 0
    for i in first..end {
        check is_digit(data[i]) else throw "bad integer"
        value = value * 10 + (data[i] - ZERO)
    }
    if negative { -value } else { value }
}

/// Parses `data[start..end]` as `[-]digits[.digits]`, at most 15 digits.
/// The single division of two exact values gives the correctly rounded result.
fn parse_decimal(data: Bytes, start: i64, end: i64) -> f64 throws str {
    let negative = start < end && data[start] == MINUS
    let first = if negative { start + 1 } else { start }
    var digits: i64 = 0
    var decimals: i64 = -1 // -1 until the dot is met
    var mantissa: i64 = 0
    var scale: f64 = 1.0
    for i in first..end {
        let byte = data[i]
        if byte == DOT && decimals < 0 && digits > 0 {
            decimals = 0
            continue
        }
        check is_digit(byte) && digits < MAX_DIGITS else throw "bad number"
        mantissa = mantissa * 10 + (byte - ZERO)
        digits += 1
        if decimals >= 0 {
            decimals += 1
            scale = scale * 10.0
        }
    }
    check digits > 0 && decimals != 0 else throw "bad number"
    let size = if decimals > 0 { (mantissa as f64) / scale } else { mantissa as f64 }
    if negative { -size } else { size }
}

/// Index of the next comma in `data[from..end]`, or `end`.
fn field_end(data: Bytes, from: i64, end: i64) -> i64 {
    var i = from
    while i < end && data[i] != COMMA { i += 1 }
    i
}

/// Parses one line `ts,open,high,low,close,volume` into `out`; returns `ts`.
fn parse_line(data: Bytes, start: i64, end: i64, mut out: Candles) -> i64 throws str {
    let ts_end = field_end(data, start, end)
    let open_end = field_end(data, ts_end + 1, end)
    let high_end = field_end(data, open_end + 1, end)
    let low_end = field_end(data, high_end + 1, end)
    let close_end = field_end(data, low_end + 1, end)
    check close_end + 1 < end else throw "expected 6 fields"
    check field_end(data, close_end + 1, end) == end else throw "expected 6 fields"

    let ts = parse_integer(data, start, ts_end)?
    out.open.push(parse_decimal(data, ts_end + 1, open_end)?)
    out.high.push(parse_decimal(data, open_end + 1, high_end)?)
    out.low.push(parse_decimal(data, high_end + 1, low_end)?)
    out.close.push(parse_decimal(data, low_end + 1, close_end)?)
    ts
}

/// Parses a whole candle file. Any malformed line is an error.
pub fn parse_candles(take symbol: str, data: Bytes) -> Candles throws str {
    var out = Candles {
        symbol: take symbol,
        open: Vec.new(),
        high: Vec.new(),
        low: Vec.new(),
        close: Vec.new(),
    }
    var previous: i64 = 0
    var line_number: i64 = 0
    var start: i64 = 0
    while start < data.len() {
        let newline = data.find_byte(NEWLINE, start)
        let next = if newline < 0 { data.len() } else { newline }
        let end = if newline > start && data[newline - 1] == RETURN { newline - 1 } else { next }
        line_number += 1
        if end > start {
            let first = out.len() == 0
            let ts = parse_line(data, start, end, mut out) catch e => {
                throw "${out.symbol}.csv:$line_number: $e"
            }
            check first || ts > previous else throw "${out.symbol}.csv:$line_number: time not increasing"
            previous = ts
        }
        start = next + 1
    }
    out
}

/// Loads every regular `.csv` file of `dir`, sorted by name in byte order.
pub fn load_dir(dir: str) -> Vec[Candles] throws str with fs.Read {
    check fs.is_dir(dir) else throw "$dir: not a directory"
    var names = fs.list_dir(dir)
    names.sort()
    var out: Vec[Candles] = Vec.new()
    for name in names {
        let path = fs.path_join(dir, name)
        if !name.ends_with(".csv") || !fs.is_file(path) { continue }
        let data = fs.read_bytes(path)
        check data.len() == fs.file_size(path) else throw "$path: cannot read"
        out.push(parse_candles(str.strip_suffix(name, ".csv"), data)?)
    }
    check out.len() > 0 else throw "$dir: no .csv file"
    out
}

fn bytes_of(text: str) -> Bytes {
    var out = Bytes.new()
    out.push_str(text)
    out
}

fn decimal(text: str) -> f64 throws str {
    parse_decimal(bytes_of(text), 0, text.len())
}

fn failure(text: str) -> str {
    let parsed = parse_candles("T", bytes_of(text)) catch e => { return e }
    "parsed ${parsed.len()}"
}

test "decimals are exact" {
    assert (decimal("0.1902") catch _ => -1.0) == 0.1902
    assert (decimal("78151.78") catch _ => -1.0) == 78151.78
    assert (decimal("-12") catch _ => 0.0) == -12.0
    assert (decimal("123456789.012345") catch _ => 0.0) == 123456789.012345
}

test "malformed decimals are rejected" {
    for text in ["", "-", ".5", "5.", "1.2.3", "1e5", "+1", " 1", "1234567890.123456"] {
        assert (decimal(text) catch _ => -1.0) == -1.0
    }
}

test "a file is parsed line by line" {
    let text = "-5,1,2.5,0.5,2,9\r\n\n7,2,3,1,2.25,x\n"
    let c = parse_candles("T", bytes_of(text)) catch e => { assert false; return }
    assert c.len() == 2 && c.symbol == "T"
    assert c.open[0] == 1.0 && c.high[0] == 2.5 && c.low[1] == 1.0 && c.close[1] == 2.25
}

test "any violation names its line" {
    assert failure("1,1,1,1,1,1\n1,1,1,1,1,1\n") == "T.csv:2: time not increasing"
    assert failure("1,1,1,1,1\n") == "T.csv:1: expected 6 fields"
    assert failure("1,1,1,1,1,\n") == "T.csv:1: expected 6 fields"
    assert failure("1,1,1,1,1,1,1\n") == "T.csv:1: expected 6 fields"
    assert failure("x,1,1,1,1,1\n") == "T.csv:1: bad integer"
    assert failure("1,1,,1,1,1\n") == "T.csv:1: bad number"
}
