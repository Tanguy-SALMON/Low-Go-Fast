/// The results of a backtest, ready to be written.
public struct Report: Sendable {
    private static let header =
        "sid,symbol,fast,slow,slope_len,slope_min_c,brk,rsi_n,rsi_hi,kstop_t,ktgt_t,hold,"
        + "trades,wins,net_bps,net_bits,hash\n"

    let backtest: Backtest
    let results: [UnitResult]

    /// - Parameter results: one result per unit of `backtest`, in unit order.
    public init(backtest: Backtest, results: [UnitResult]) {
        precondition(results.count == backtest.unitCount)
        self.backtest = backtest
        self.results = results
    }

    /// The results file: the header, then one line per unit.
    public func resultsFile() -> String {
        var text = Self.header
        var unit = 0
        for setting in backtest.settings {
            for candles in backtest.symbols {
                text += Self.line(setting, symbol: candles.symbol, results[unit])
                unit += 1
            }
        }
        return text
    }

    private static func line(_ setting: Setting, symbol: String, _ result: UnitResult) -> String {
        let parameters = [
            setting.fast, setting.slow, setting.slopeLength, setting.slopeMinimumHundredths,
            setting.breakout, setting.rsiPeriod, setting.rsiHigh, setting.stopTenths,
            setting.targetTenths, setting.hold, result.trades, result.wins,
        ]
        let integers = parameters.map(String.init).joined(separator: ",")
        let net = "\(formatFixed6(result.netBps)),\(formatHex(result.netBps.bitPattern))"
        return "\(setting.id),\(symbol),\(integers),\(net),\(formatHex(result.hash))\n"
    }

    /// The comparison line of stdout: totals over the run units, in unit order.
    public func totalsLine() -> String {
        var trades = 0
        var wins = 0
        var net = 0.0
        var hash = Fnv1a()
        for result in results {
            trades += result.trades
            wins += result.wins
            net += result.netBps
            hash.combine(littleEndian: result.hash)
        }
        return "trades=\(trades) wins=\(wins) net_bps=\(formatFixed6(net))"
            + " net_bits=\(formatHex(net.bitPattern)) hash=\(formatHex(hash.value))"
    }
}
