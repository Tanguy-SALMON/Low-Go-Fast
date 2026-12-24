//! Results file and stdout summary (SPEC section 8).

use std::fmt::{self, Write};

use crate::candles::Candles;
use crate::fnv::Fnv1a;
use crate::grid::{GRID_SIZE, Setting};
use crate::runner::units;
use crate::simulation::UnitResult;

/// First line of the results file.
const HEADER: &str = "sid,symbol,fast,slow,slope_len,slope_min_c,brk,rsi_n,rsi_hi,kstop_t,ktgt_t,hold,\
trades,wins,net_bps,net_bits,hash";

/// A net result displayed as `net_bps`: 6 decimals of the exact binary value, ties to even, sign bit kept.
///
/// `std` formats `{:.6}` from the exact value; the tests check it against the integer method of SPEC 8.4.
struct Bps(f64);

impl fmt::Display for Bps {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{:.6}", self.0)
    }
}

/// Text of the results file: the header, then one line per unit in unit order.
pub fn results_text(
    settings: &[Setting],
    symbols: &[Candles],
    results: &[UnitResult],
) -> Result<String, fmt::Error> {
    let mut text = String::new();
    writeln!(text, "{HEADER}")?;
    for (unit, result) in units(settings, symbols).zip(results) {
        write_unit(&mut text, unit.setting, &unit.candles.symbol, result)?;
    }
    Ok(text)
}

/// Appends the line of one unit.
fn write_unit(text: &mut String, s: &Setting, symbol: &str, result: &UnitResult) -> fmt::Result {
    write!(text, "{},{symbol},{},{},", s.sid, s.fast, s.slow)?;
    write!(text, "{},{},{},", s.slope_len, s.slope_min_c, s.brk)?;
    write!(text, "{},{},{},", s.rsi_n, s.rsi_hi, s.kstop_t)?;
    write!(text, "{},{},", s.ktgt_t, s.hold)?;
    writeln!(
        text,
        "{},{},{},{:016x},{:016x}",
        result.trades,
        result.wins,
        Bps(result.net),
        result.net.to_bits(),
        result.hash
    )
}

/// Totals over the run units, in unit order; displayed as stdout lines 2 and 3.
#[derive(Debug, PartialEq)]
pub struct Summary {
    symbols: usize,
    bars: usize,
    units: usize,
    trades: u64,
    wins: u64,
    net: f64,
    hash: u64,
}

impl Summary {
    /// Adds up the results.
    pub fn new(symbols: &[Candles], results: &[UnitResult]) -> Self {
        let (mut trades, mut wins, mut net, mut hash) = (0, 0, 0.0, Fnv1a::new());
        for result in results {
            trades += u64::from(result.trades);
            wins += u64::from(result.wins);
            net += result.net;
            hash.write_u64(result.hash);
        }
        Self {
            symbols: symbols.len(),
            bars: symbols.iter().map(Candles::len).sum(),
            units: results.len(),
            trades,
            wins,
            net,
            hash: hash.finish(),
        }
    }
}

impl fmt::Display for Summary {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        writeln!(
            f,
            "symbols={} bars={} settings={GRID_SIZE} units={}",
            self.symbols, self.bars, self.units
        )?;
        write!(
            f,
            "trades={} wins={} net_bps={} net_bits={:016x} hash={:016x}",
            self.trades,
            self.wins,
            Bps(self.net),
            self.net.to_bits(),
            self.hash
        )
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The integer method of SPEC 8.4, for `|x| < 2^100`: an independent reference for the formatter.
    fn exact_bps(x: f64) -> String {
        let bits = x.to_bits();
        let biased = (bits >> 52 & 0x7ff) as i32;
        let fraction = bits & ((1 << 52) - 1);
        let (m, e) = match biased {
            0 => (fraction, -1074),
            _ => (fraction | 1 << 52, biased - 1075),
        };
        let p = u128::from(m) * 15_625;
        let shift = e + 6;
        let q = if shift >= 0 {
            p << shift
        } else if shift < -100 {
            0
        } else {
            let floor = p >> -shift;
            let rest = p - (floor << -shift);
            let half = 1_u128 << (-shift - 1);
            floor + u128::from(rest > half || (rest == half && floor % 2 == 1))
        };
        let sign = if x.is_sign_negative() { "-" } else { "" };
        format!("{sign}{}.{:06}", q / 1_000_000, q % 1_000_000)
    }

    #[test]
    fn net_bps_test_vectors() {
        for (value, expected) in [
            (0.0078125, "0.007812"),
            (-0.0078125, "-0.007812"),
            (2.5e-7, "0.000000"),
            (-2.5e-7, "-0.000000"),
            (5e-7, "0.000000"),
            (1.5e-6, "0.000002"),
            (123.4567885, "123.456789"),
            (-0.0, "-0.000000"),
            (1.0 / 3.0, "0.333333"),
        ] {
            assert_eq!(Bps(value).to_string(), expected, "{value:e}");
            assert_eq!(exact_bps(value), expected, "{value:e}");
        }
    }

    #[test]
    fn net_bps_equals_the_integer_method() {
        // Exact ties: odd multiples of 2^-7 have 7 decimals ending in 5.
        for k in 0..20_000 {
            let tie = f64::from(2 * k + 1) / 128.0;
            assert_eq!(Bps(tie).to_string(), exact_bps(tie), "{tie:e}");
        }
        // Pseudo-random bit patterns with |x| between about 2^-60 and 2^60.
        let mut hash = Fnv1a::new();
        for k in 0..100_000 {
            hash.write_u64(k);
            let bits = hash.finish();
            let exponent = 963 + (bits >> 52 & 0x7ff) % 121;
            let x = f64::from_bits(bits & !(0x7ff << 52) | exponent << 52);
            assert_eq!(Bps(x).to_string(), exact_bps(x), "{x:e}");
        }
    }

    #[test]
    fn a_result_line() {
        let result = UnitResult {
            trades: 889,
            wins: 378,
            net: f64::from_bits(0xc0c2_4ffa_bf22_ab9f),
            hash: 0x0c98_41af_f8c0_54e0,
        };
        let mut text = String::new();
        write_unit(&mut text, &crate::grid::settings(1)[0], "ADAUSDT", &result).unwrap();
        assert_eq!(
            text,
            "0,ADAUSDT,5,50,20,10,20,9,70,15,20,60,889,378,-9375.958958,c0c24ffabf22ab9f,0c9841aff8c054e0\n"
        );
    }
}
