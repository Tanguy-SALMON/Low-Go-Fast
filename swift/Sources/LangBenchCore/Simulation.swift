/// What one unit (one setting on one symbol) produced.
public struct UnitResult: Equatable, Sendable {
    public internal(set) var trades = 0
    public internal(set) var wins = 0
    /// Sum of the net trade results, in bps, in trade order.
    public internal(set) var netBps = 0.0
    /// FNV-1a hash of the trades.
    public internal(set) var hash = Fnv1a().value
}

/// Direction of a position; the raw value is the byte that is hashed.
private enum Side: UInt8 {
    case long = 1
    case short = 2
}

/// An open position, filled at the open of bar `entryIndex`.
private struct Position {
    let side: Side
    let entryIndex: Int
    let entry: Double
    let stop: Double
    let target: Double
}

/// Runs units one after the other, reusing its scratch arrays. Every indicator is recomputed for every
/// unit: the arrays are reused, never their contents.
struct Simulator {
    /// Fee (3 bps) and slippage (2 bps) per side, for two sides.
    private static let costBps = 10.0

    private var emaFast: [Double]
    private var emaSlow: [Double]
    private var atr: [Double]
    private var rsi: [Double]
    private var slope: [Double]
    private var highest: [Double]
    private var lowest: [Double]

    /// - Parameter capacity: the most bars any symbol has.
    init(capacity: Int) {
        let scratch = [Double](repeating: 0.0, count: capacity)
        emaFast = scratch
        emaSlow = scratch
        atr = scratch
        rsi = scratch
        slope = scratch
        highest = scratch
        lowest = scratch
    }

    /// Computes the indicators, then replays the candles with one setting.
    mutating func run(_ setting: Setting, on candles: Candles) -> UnitResult {
        Indicators.ema(of: candles.close, period: setting.fast, into: &emaFast)
        Indicators.ema(of: candles.close, period: setting.slow, into: &emaSlow)
        Indicators.atr(of: candles, into: &atr)
        Indicators.rsi(of: candles.close, period: setting.rsiPeriod, into: &rsi)
        Indicators.slope(of: candles.close, length: setting.slopeLength, into: &slope)
        Indicators.channel(of: candles, length: setting.breakout, highest: &highest, lowest: &lowest)
        return replay(setting, on: candles)
    }

    /// The bar loop: manage the open position on each bar, then look for a signal at its close.
    private func replay(_ setting: Setting, on candles: Candles) -> UnitResult {
        let rules = Rules(setting)
        let warmUp = setting.warmUp
        let lastBar = candles.count - 1
        var result = UnitResult()
        var hash = Fnv1a()
        var position: Position?

        for t in 0..<candles.count {
            if let open = position,
                let price = Self.exitPrice(of: open, on: candles, at: t, hold: setting.hold)
            {
                let net = Self.netBps(of: open, exit: price)
                result.trades += 1
                if net > 0.0 { result.wins += 1 }
                result.netBps += net
                hash.combine(littleEndian: UInt64(open.entryIndex))
                hash.combine(littleEndian: UInt64(t))
                hash.combine(open.side.rawValue)
                position = nil
            }
            if position == nil, t >= warmUp, t < lastBar, let side = signal(rules, on: candles, at: t) {
                position = Self.enter(side, rules, at: t + 1, price: candles.open[t + 1], atr: atr[t])
            }
        }
        result.hash = hash.value
        return result
    }

    /// The setting's thresholds converted to `Double` once per unit.
    private struct Rules {
        let slopeMinimum: Double
        let rsiCeiling: Double
        let rsiFloor: Double
        let stopMultiple: Double
        let targetMultiple: Double

        init(_ setting: Setting) {
            slopeMinimum = Double(setting.slopeMinimumHundredths) / 100.0
            rsiCeiling = Double(setting.rsiHigh)
            rsiFloor = Double(100 - setting.rsiHigh)
            stopMultiple = Double(setting.stopTenths) / 10.0
            targetMultiple = Double(setting.targetTenths) / 10.0
        }
    }

    /// The side to enter after the close of bar `t`, from bars up to `t` only.
    private func signal(_ rules: Rules, on candles: Candles, at t: Int) -> Side? {
        guard atr[t] > 0.0 else { return nil }
        let close = candles.close[t]
        if emaFast[t] > emaSlow[t], slope[t] > rules.slopeMinimum, rsi[t] < rules.rsiCeiling,
            close > highest[t]
        {
            return .long
        }
        if emaFast[t] < emaSlow[t], slope[t] < -rules.slopeMinimum, rsi[t] > rules.rsiFloor,
            close < lowest[t]
        {
            return .short
        }
        return nil
    }

    /// Opens a position at `price`, with the stop and target at their ATR distances.
    private static func enter(
        _ side: Side, _ rules: Rules, at index: Int, price: Double, atr: Double
    ) -> Position {
        let stopDistance = rules.stopMultiple * atr
        let targetDistance = rules.targetMultiple * atr
        switch side {
        case .long:
            return Position(
                side: side, entryIndex: index, entry: price,
                stop: price - stopDistance, target: price + targetDistance)
        case .short:
            return Position(
                side: side, entryIndex: index, entry: price,
                stop: price + stopDistance, target: price - targetDistance)
        }
    }

    /// The exit price if the position closes on bar `t`. The stop goes before the target, and a gap
    /// through a level fills at the open.
    private static func exitPrice(
        of position: Position, on candles: Candles, at t: Int, hold: Int
    ) -> Double? {
        let open = candles.open[t]
        let high = candles.high[t]
        let low = candles.low[t]
        switch position.side {
        case .long:
            if open <= position.stop { return open }
            if low <= position.stop { return position.stop }
            if open >= position.target { return open }
            if high >= position.target { return position.target }
        case .short:
            if open >= position.stop { return open }
            if high >= position.stop { return position.stop }
            if open <= position.target { return open }
            if low <= position.target { return position.target }
        }
        let isTimeUp = t - position.entryIndex + 1 >= hold || t == candles.count - 1
        return isTimeUp ? candles.close[t] : nil
    }

    /// The trade's result in bps of the entry price, after costs.
    private static func netBps(of position: Position, exit: Double) -> Double {
        let difference = position.side == .long ? exit - position.entry : position.entry - exit
        let quotient = difference / position.entry
        let gross = quotient * 10000.0
        return gross - costBps
    }
}
