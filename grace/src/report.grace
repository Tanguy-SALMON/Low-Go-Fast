//! The results file and the comparison line.

use std.math
use candles.{Candles}
use fnv
use grid.{Setting}
use numfmt
use strategy.{UnitResult}

const HEADER: str = "sid,symbol,fast,slow,slope_len,slope_min_c,brk,rsi_n,rsi_hi,kstop_t,ktgt_t,hold,trades,wins,net_bps,net_bits,hash\n"

fn bits_hex(x: f64) -> str {
    numfmt.hex16(math.f64_to_bits(x) as u64)
}

fn push_row(mut out: StringBuilder, s: Setting, symbol: str, r: UnitResult) {
    out.push_str("${s.sid},$symbol,${s.fast},${s.slow},${s.slope_len},${s.slope_min_c},")
    out.push_str("${s.brk},${s.rsi_n},${s.rsi_hi},${s.kstop_t},${s.ktgt_t},${s.hold},")
    out.push_str("${r.trades},${r.wins},${numfmt.fixed6(r.net)},${bits_hex(r.net)},")
    out.push_str("${numfmt.hex16(r.hash)}\n")
}

/// Builds the results file: a header, then one line per unit in unit order.
pub fn results_text(symbols: Vec[Candles], settings: Vec[Setting], results: Vec[UnitResult]) -> str
    requires results.len() == settings.len() * symbols.len()
{
    var out = StringBuilder.new()
    out.push_str(HEADER)
    var u: i64 = 0
    for s in settings {
        for c in symbols {
            push_row(mut out, s, c.symbol, results[u])
            u += 1
        }
    }
    out.finish()
}

/// Sums all units, in unit order, into the line that identifies a run.
pub fn totals_line(results: Vec[UnitResult]) -> str {
    var total = UnitResult.empty()
    for r in results {
        total.trades += r.trades
        total.wins += r.wins
        total.net = total.net + r.net
        total.hash = fnv.add_u64(total.hash, r.hash)
    }
    let net = numfmt.fixed6(total.net)
    let hash = numfmt.hex16(total.hash)
    "trades=${total.trades} wins=${total.wins} net_bps=$net net_bits=${bits_hex(total.net)} hash=$hash"
}

test "one row per unit, in the documented format" {
    let c = Candles { symbol: "AB", open: [], high: [], low: [], close: [] }
    let s = Setting {
        sid: 3, fast: 5, slow: 50, slope_len: 20, slope_min_c: 10, brk: 20, rsi_n: 9,
        rsi_hi: 70, kstop_t: 15, ktgt_t: 20, hold: 60,
    }
    let text = results_text([c], [s], [UnitResult.empty()])
    let row = "3,AB,5,50,20,10,20,9,70,15,20,60,0,0,0.000000,0000000000000000,cbf29ce484222325\n"
    assert text == HEADER + row
}
