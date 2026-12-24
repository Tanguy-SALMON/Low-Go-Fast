/// One point of the parameter grid.
public struct Setting: Equatable, Sendable {
    /// Position in the full grid, whatever the step.
    public let id: Int
    /// EMA periods.
    public let fast: Int
    public let slow: Int
    /// Regression window, in bars.
    public let slopeLength: Int
    /// Minimum slope, hundredths of a bps per bar.
    public let slopeMinimumHundredths: Int
    /// Breakout lookback, in bars.
    public let breakout: Int
    public let rsiPeriod: Int
    /// RSI ceiling for longs; the floor for shorts is `100 - rsiHigh`.
    public let rsiHigh: Int
    /// Stop and target distances, tenths of ATR.
    public let stopTenths: Int
    public let targetTenths: Int
    /// Time exit, bars held.
    public let hold: Int

    /// First bar on which every indicator is valid.
    var warmUp: Int {
        max(slow - 1, fast - 1, Indicators.atrPeriod, rsiPeriod, slopeLength - 1, breakout)
    }

    /// The full grid of 2,304 settings; the first field varies slowest.
    public static func grid() -> [Setting] {
        var settings: [Setting] = []
        for fast in [5, 10, 20] {
            for slow in [50, 100, 200] {
                for slopeLength in [20, 40] {
                    for slopeMinimum in [10, 40] {
                        for breakout in [20, 40] {
                            for rsiPeriod in [9, 14] {
                                for rsiHigh in [70, 80] {
                                    for stop in [15, 25] {
                                        for target in [20, 40] {
                                            for hold in [60, 240] {
                                                settings.append(
                                                    Setting(
                                                        id: settings.count, fast: fast, slow: slow,
                                                        slopeLength: slopeLength,
                                                        slopeMinimumHundredths: slopeMinimum,
                                                        breakout: breakout, rsiPeriod: rsiPeriod,
                                                        rsiHigh: rsiHigh, stopTenths: stop,
                                                        targetTenths: target, hold: hold))
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        return settings
    }
}
