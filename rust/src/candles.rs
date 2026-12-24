//! Loading and exact parsing of the candle files (SPEC section 3).

use std::fs;
use std::path::{Path, PathBuf};

use crate::error::Error;

/// Extension of a candle file; the rest of the file name is the symbol.
const SUFFIX: &str = ".csv";

/// Exact powers of ten: `POW10[k]` divides a price that has `k` decimals.
const POW10: [f64; 16] = [
    1.0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15,
];

/// First integer with more than the 15 significant digits a price may have.
const MANTISSA_LIMIT: u64 = 1_000_000_000_000_000;

/// All candles of one symbol, one array per field, indexed by bar.
#[derive(Debug, Default, PartialEq)]
pub struct Candles {
    /// File name without `.csv`.
    pub symbol: String,
    /// Opening prices.
    pub open: Vec<f64>,
    /// Highest prices.
    pub high: Vec<f64>,
    /// Lowest prices.
    pub low: Vec<f64>,
    /// Closing prices.
    pub close: Vec<f64>,
}

impl Candles {
    /// Number of bars.
    pub fn len(&self) -> usize {
        self.close.len()
    }

    /// Whether there is no bar at all.
    pub fn is_empty(&self) -> bool {
        self.close.is_empty()
    }
}

/// One parsed line.
#[derive(Debug, PartialEq)]
struct Bar {
    ts: i64,
    open: f64,
    high: f64,
    low: f64,
    close: f64,
}

/// Loads every `*.csv` file of `dir`, sorted by file name in byte order.
pub fn load_dir(dir: &Path) -> Result<Vec<Candles>, Error> {
    let files = list_files(dir)?;
    if files.is_empty() {
        return Err(Error::Data {
            path: dir.to_path_buf(),
            reason: "no .csv file in the data folder",
        });
    }
    files
        .iter()
        .map(|(symbol, path)| load_file(symbol, path))
        .collect()
}

/// Lists the `(symbol, path)` pairs of the candle files of `dir`, in symbol index order.
fn list_files(dir: &Path) -> Result<Vec<(String, PathBuf)>, Error> {
    let mut names = Vec::new();
    for entry in fs::read_dir(dir).map_err(Error::io(dir))? {
        let path = entry.map_err(Error::io(dir))?.path();
        let Some(name) = path.file_name() else {
            continue;
        };
        if !name.as_encoded_bytes().ends_with(SUFFIX.as_bytes())
            || !fs::metadata(&path).map_err(Error::io(&path))?.is_file()
        {
            continue;
        }
        let Some(name) = name.to_str() else {
            return Err(Error::Data {
                path,
                reason: "file name is not UTF-8",
            });
        };
        names.push(name.to_owned());
    }
    // Sort on the full names: without the suffix, "A-B" and "A" could compare differently.
    names.sort_unstable();
    Ok(names
        .into_iter()
        .map(|name| {
            let symbol = name.strip_suffix(SUFFIX).unwrap_or(&name).to_owned();
            (symbol, dir.join(name))
        })
        .collect())
}

/// Reads and parses one candle file.
fn load_file(symbol: &str, path: &Path) -> Result<Candles, Error> {
    let text = fs::read(path).map_err(Error::io(path))?;
    parse_candles(symbol, &text).map_err(|(line, reason)| Error::Candle {
        path: path.to_path_buf(),
        line,
        reason,
    })
}

/// Parses a whole file; an error is the 1-based line number and the broken rule.
fn parse_candles(symbol: &str, text: &[u8]) -> Result<Candles, (usize, &'static str)> {
    let mut candles = Candles {
        symbol: symbol.to_owned(),
        ..Candles::default()
    };
    let mut previous_ts = None;
    for (index, line) in text.split(|&byte| byte == b'\n').enumerate() {
        let line = line.strip_suffix(b"\r").unwrap_or(line);
        if line.is_empty() {
            continue;
        }
        let bar = parse_line(line).map_err(|reason| (index + 1, reason))?;
        if previous_ts.is_some_and(|previous| bar.ts <= previous) {
            return Err((index + 1, "timestamp is not strictly increasing"));
        }
        previous_ts = Some(bar.ts);
        candles.open.push(bar.open);
        candles.high.push(bar.high);
        candles.low.push(bar.low);
        candles.close.push(bar.close);
    }
    Ok(candles)
}

/// Parses `ts,open,high,low,close,volume`; the volume must be present but is not used.
fn parse_line(line: &[u8]) -> Result<Bar, &'static str> {
    let mut fields = line.split(|&byte| byte == b',');
    let mut next = || fields.next().ok_or("expected 6 fields");
    let (ts, open, high, low, close, volume) =
        (next()?, next()?, next()?, next()?, next()?, next()?);
    if fields.next().is_some() {
        return Err("expected 6 fields");
    }
    if volume.is_empty() {
        return Err("empty volume");
    }
    Ok(Bar {
        ts: parse_timestamp(ts)?,
        open: parse_price(open)?,
        high: parse_price(high)?,
        low: parse_price(low)?,
        close: parse_price(close)?,
    })
}

/// Splits an optional leading `-` from `field`.
fn split_sign(field: &[u8]) -> (bool, &[u8]) {
    match field.strip_prefix(b"-") {
        Some(rest) => (true, rest),
        None => (false, field),
    }
}

/// Parses a signed decimal integer.
fn parse_timestamp(field: &[u8]) -> Result<i64, &'static str> {
    const BAD: &str = "bad timestamp";
    let (negative, digits) = split_sign(field);
    if digits.is_empty() {
        return Err(BAD);
    }
    let mut value = 0_i64;
    for &byte in digits {
        if !byte.is_ascii_digit() {
            return Err(BAD);
        }
        value = value
            .checked_mul(10)
            .and_then(|v| v.checked_add(i64::from(byte - b'0')))
            .ok_or(BAD)?;
    }
    Ok(if negative { -value } else { value })
}

/// Parses `[-]digits[.digits]` exactly: the digits as an integer, then one division by an exact power of ten.
fn parse_price(field: &[u8]) -> Result<f64, &'static str> {
    const BAD: &str = "bad price";
    let (negative, digits) = split_sign(field);
    let mut mantissa = 0_u64;
    let mut dot = None;
    for (index, &byte) in digits.iter().enumerate() {
        match byte {
            b'0'..=b'9' => {
                mantissa = mantissa * 10 + u64::from(byte - b'0');
                if mantissa >= MANTISSA_LIMIT {
                    return Err("price has more than 15 significant digits");
                }
            }
            b'.' if dot.is_none() => dot = Some(index),
            _ => return Err(BAD),
        }
    }
    let whole_digits = dot.unwrap_or(digits.len());
    let decimals = dot.map_or(0, |index| digits.len() - index - 1);
    if whole_digits == 0 || (dot.is_some() && decimals == 0) {
        return Err(BAD);
    }
    let scale = POW10.get(decimals).ok_or("price has too many decimals")?;
    // Exact conversion: the mantissa is below 1e15 < 2^53.
    let mut value = mantissa as f64;
    if decimals > 0 {
        value /= scale;
    }
    Ok(if negative { -value } else { value })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn prices_equal_the_correctly_rounded_decimal() {
        for text in [
            "0.1902",
            "78151.78",
            "0.07464",
            "700",
            "-1.5",
            "0.1",
            "123456789.012345",
            "0.000000000000001",
        ] {
            let expected: f64 = text.parse().unwrap();
            let parsed = parse_price(text.as_bytes()).unwrap();
            assert_eq!(parsed.to_bits(), expected.to_bits(), "{text}");
        }
        assert_eq!(parse_price(b"-0.0").unwrap().to_bits(), (-0.0_f64).to_bits());
    }

    #[test]
    fn bad_prices_are_rejected() {
        for text in [
            "", "-", ".", "1.", ".5", "1.2.3", "1e5", "+1", " 1", "--1", "nan",
            "1234567890123456", "0.0000000000000001",
        ] {
            assert!(parse_price(text.as_bytes()).is_err(), "{text:?}");
        }
    }

    #[test]
    fn timestamps() {
        assert_eq!(parse_timestamp(b"1793796180"), Ok(1_793_796_180));
        assert_eq!(parse_timestamp(b"-60"), Ok(-60));
        for text in ["", "-", "+1", "1.0", "99999999999999999999"] {
            assert!(parse_timestamp(text.as_bytes()).is_err(), "{text:?}");
        }
    }

    #[test]
    fn a_file_accepts_crlf_and_skips_empty_lines() {
        let candles = parse_candles("X", b"1,1.0,2.0,0.5,1.5,9\r\n\n2,3,4,2,3.5,0\n").unwrap();
        assert_eq!(candles.symbol, "X");
        assert_eq!(candles.open, [1.0, 3.0]);
        assert_eq!(candles.high, [2.0, 4.0]);
        assert_eq!(candles.low, [0.5, 2.0]);
        assert_eq!(candles.close, [1.5, 3.5]);
    }

    #[test]
    fn a_bad_line_stops_with_its_number() {
        let line_of = |text: &[u8]| parse_candles("X", text).unwrap_err().0;
        assert_eq!(line_of(b"1,1,1,1,1,1\n1,1,1,1,1,1\n"), 2, "same timestamp");
        assert_eq!(line_of(b"1,1,1,1,1\n"), 1, "five fields");
        assert_eq!(line_of(b"1,1,1,1,1,1,1\n"), 1, "seven fields");
        assert_eq!(line_of(b"1,1,1,1,1,\n"), 1, "empty volume");
        assert_eq!(line_of(b"1,1,1,1,1,1\n2,1,x,1,1,1\n"), 2, "bad character");
    }
}
