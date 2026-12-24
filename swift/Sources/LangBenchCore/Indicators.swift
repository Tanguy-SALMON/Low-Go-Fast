/// The indicators of section 4 of the specification.
///
/// Each function fills `output`, which has one entry per bar; entries before the first valid bar are left
/// untouched and must not be read. A series too short for the period leaves everything untouched.
///
/// Every floating-point step is one statement, as the specification writes it. Swift never contracts a
/// product and a sum into a fused multiply-add on its own (that needs an explicit `addingProduct`).
enum Indicators {
    /// The ATR period is not part of the grid.
    static let atrPeriod = 14

    /// Exponential moving average, seeded with the plain mean. First valid bar: `period - 1`.
    static func ema(of close: [Double], period: Int, into output: inout [Double]) {
        guard close.count >= period else { return }
        var sum = 0.0
        for i in 0..<period {
            sum += close[i]
        }
        var average = sum / Double(period)
        output[period - 1] = average

        let alpha = 2.0 / Double(period + 1)
        for i in period..<close.count {
            let difference = close[i] - average
            let move = alpha * difference
            average += move
            output[i] = average
        }
    }

    /// Wilder average true range. First valid bar: `atrPeriod`.
    static func atr(of candles: Candles, into output: inout [Double]) {
        guard candles.count > atrPeriod else { return }
        let divisor = Double(atrPeriod)
        let weight = Double(atrPeriod - 1)
        var sum = 0.0
        for i in 1...atrPeriod {
            sum += trueRange(of: candles, at: i)
        }
        var average = sum / divisor
        output[atrPeriod] = average

        for i in (atrPeriod + 1)..<candles.count {
            let product = average * weight
            let total = product + trueRange(of: candles, at: i)
            average = total / divisor
            output[i] = average
        }
    }

    /// Largest of high - low and the distances of high and low to the previous close; `i >= 1`.
    private static func trueRange(of candles: Candles, at i: Int) -> Double {
        let previousClose = candles.close[i - 1]
        let range = candles.high[i] - candles.low[i]
        let up = abs(candles.high[i] - previousClose)
        let down = abs(candles.low[i] - previousClose)
        var largest = range
        if up > largest { largest = up }
        if down > largest { largest = down }
        return largest
    }

    /// Wilder relative strength index. First valid bar: `period`.
    static func rsi(of close: [Double], period: Int, into output: inout [Double]) {
        guard close.count > period else { return }
        let divisor = Double(period)
        let weight = Double(period - 1)
        var gainSum = 0.0
        var lossSum = 0.0
        for i in 1...period {
            let change = close[i] - close[i - 1]
            gainSum += change > 0.0 ? change : 0.0
            lossSum += change < 0.0 ? -change : 0.0
        }
        var averageGain = gainSum / divisor
        var averageLoss = lossSum / divisor
        output[period] = rsiValue(averageGain: averageGain, averageLoss: averageLoss)

        for i in (period + 1)..<close.count {
            let change = close[i] - close[i - 1]
            let gainProduct = averageGain * weight
            let gainTotal = gainProduct + (change > 0.0 ? change : 0.0)
            averageGain = gainTotal / divisor
            let lossProduct = averageLoss * weight
            let lossTotal = lossProduct + (change < 0.0 ? -change : 0.0)
            averageLoss = lossTotal / divisor
            output[i] = rsiValue(averageGain: averageGain, averageLoss: averageLoss)
        }
    }

    /// RSI from the smoothed gain and loss; 50 when the price did not move at all.
    static func rsiValue(averageGain: Double, averageLoss: Double) -> Double {
        if averageLoss == 0.0 { return averageGain == 0.0 ? 50.0 : 100.0 }
        let strength = averageGain / averageLoss
        let denominator = 1.0 + strength
        let fraction = 100.0 / denominator
        return 100.0 - fraction
    }

    /// Linear-regression slope in bps of the close per bar, computed directly in O(length) per bar.
    /// First valid bar: `length - 1`.
    static func slope(of close: [Double], length: Int, into output: inout [Double]) {
        guard close.count >= length else { return }
        let half = Double(length - 1) / 2.0
        let weights = (0..<length).map { Double($0) - half }
        let sumOfSquares = Double(length * (length * length - 1)) / 12.0
        for i in (length - 1)..<close.count {
            let base = i - length + 1
            var sum = 0.0
            for j in 0..<length {
                let product = weights[j] * close[base + j]
                sum += product
            }
            let slope = sum / sumOfSquares
            let relative = slope / close[i]
            output[i] = relative * 10000.0
        }
    }

    /// Highest high and lowest low of the `length` bars before each bar, scanned directly in O(length)
    /// per bar. First valid bar: `length`.
    static func channel(
        of candles: Candles, length: Int, highest: inout [Double], lowest: inout [Double]
    ) {
        guard candles.count > length else { return }
        for i in length..<candles.count {
            var top = candles.high[i - length]
            var bottom = candles.low[i - length]
            for j in (i - length + 1)..<i {
                if candles.high[j] > top { top = candles.high[j] }
                if candles.low[j] < bottom { bottom = candles.low[j] }
            }
            highest[i] = top
            lowest[i] = bottom
        }
    }
}
