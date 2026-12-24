import Testing

@testable import LangBenchCore

/// Candles from closes, with the high and low `spread` away and the open at the previous close.
private func makeCandles(closes: [Double], spread: Double = 1.0) -> Candles {
    var candles = Candles(symbol: "T")
    candles.timestamps = Array(closes.indices)
    candles.close = closes
    candles.open = closes.prefix(1) + closes.dropLast()
    candles.high = closes.map { $0 + spread }
    candles.low = closes.map { $0 - spread }
    return candles
}

@Suite struct IndicatorTests {
    @Test func emaSeedsWithTheMean() {
        var output = [Double](repeating: -1, count: 5)
        Indicators.ema(of: [1, 2, 3, 4, 8], period: 3, into: &output)
        #expect(output == [-1, -1, 2, 3, 5.5])  // alpha = 0.5
    }

    @Test func atrOfAConstantRange() {
        let candles = makeCandles(closes: [Double](repeating: 10, count: 20))
        var output = [Double](repeating: -1, count: 20)
        Indicators.atr(of: candles, into: &output)
        #expect(output[13] == -1)
        #expect(output[14...].allSatisfy { $0 == 2 })
    }

    @Test func atrCountsTheGap() {
        let candles = makeCandles(closes: [Double](repeating: 10, count: 15) + [24])
        var output = [Double](repeating: 0, count: 16)
        Indicators.atr(of: candles, into: &output)
        #expect(output[15] == (2.0 * 13.0 + 15.0) / 14.0)
    }

    @Test func rsiEdgeCases() {
        #expect(Indicators.rsiValue(averageGain: 0, averageLoss: 0) == 50)
        #expect(Indicators.rsiValue(averageGain: 1, averageLoss: 0) == 100)
        #expect(Indicators.rsiValue(averageGain: 0, averageLoss: 1) == 0)
        #expect(Indicators.rsiValue(averageGain: 3, averageLoss: 1) == 75)
    }

    @Test func rsiSmoothing() {
        var output = [Double](repeating: -1, count: 4)
        Indicators.rsi(of: [10, 11, 10, 13], period: 2, into: &output)
        // Seed: gain 0.5, loss 0.5. Then gain (0.5 + 3) / 2 = 1.75, loss 0.25: strength 7.
        #expect(output == [-1, -1, 50, 87.5])
    }

    @Test func slopeOfALine() {
        var output = [Double](repeating: -1, count: 5)
        Indicators.slope(of: [100, 102, 104, 106, 108], length: 4, into: &output)
        #expect(output[2] == -1)
        #expect(output[3] == 2.0 / 106.0 * 10000.0)
        #expect(output[4] == 2.0 / 108.0 * 10000.0)
    }

    @Test func channelExcludesTheCurrentBar() {
        let candles = makeCandles(closes: [5, 9, 3, 20])
        var highest = [Double](repeating: -1, count: 4)
        var lowest = highest
        Indicators.channel(of: candles, length: 2, highest: &highest, lowest: &lowest)
        #expect(highest == [-1, -1, 10, 10])
        #expect(lowest == [-1, -1, 4, 2])
    }

    @Test func shortSeriesIsLeftUntouched() {
        let candles = makeCandles(closes: [1, 2])
        var output = [0.0, 0.0]
        var other = output
        Indicators.ema(of: candles.close, period: 5, into: &output)
        Indicators.atr(of: candles, into: &output)
        Indicators.rsi(of: candles.close, period: 9, into: &output)
        Indicators.slope(of: candles.close, length: 20, into: &output)
        Indicators.channel(of: candles, length: 20, highest: &output, lowest: &other)
        #expect(output == [0, 0])
    }
}

@Suite struct BacktestTests {
    @Test func gridOrderAndSize() {
        let grid = Setting.grid()
        #expect(grid.count == 2304)
        #expect(grid.map(\.id) == Array(0..<2304))
        #expect(grid[1].hold == 240)
        #expect(grid[2].targetTenths == 40)
        #expect(grid[2303].fast == 20)
        #expect(Backtest(symbols: [], grid: grid, step: 16).settings.count == 144)
    }

    /// Flat, then a zigzag rise that breaks out. The step is odd so that every field of the grid varies.
    @Test func resultsDoNotDependOnThreads() {
        let flat = [Double](repeating: 100, count: 210)
        let rise = (0..<90).map { 100 + Double($0) * 0.5 - Double($0 % 3) }
        let candles = makeCandles(closes: flat + rise)
        let backtest = Backtest(symbols: [candles, candles], grid: Setting.grid(), step: 37)
        let single = backtest.run(threads: 1)
        #expect(single.contains { $0.trades > 0 })
        #expect(single.allSatisfy { $0.wins <= $0.trades })
        #expect(single == backtest.run(threads: 4))
    }

    @Test func noTradeKeepsTheHashOffset() {
        let candles = makeCandles(closes: [Double](repeating: 100, count: 300))
        let backtest = Backtest(symbols: [candles], grid: Setting.grid(), step: 2304)
        #expect(backtest.run(threads: 1) == [UnitResult()])
        let report = Report(backtest: backtest, results: [UnitResult()])
        #expect(
            report.resultsFile().hasSuffix(
                "\n0,T,5,50,20,10,20,9,70,15,20,60,0,0,0.000000,0000000000000000,cbf29ce484222325\n"))
    }
}
