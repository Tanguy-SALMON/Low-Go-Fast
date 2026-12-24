#import "LBIndicators.h"

void LBComputeEMA(LBBars bars, NSInteger period, double *out) {
    const double *close = bars.close;
    const NSInteger count = bars.count;
    if (count < period) {
        return;
    }
    double sum = 0.0;
    for (NSInteger i = 0; i < period; i++) {
        sum = sum + close[i];
    }
    double ema = sum / (double)period;
    out[period - 1] = ema;
    const double alpha = 2.0 / (double)(period + 1);
    for (NSInteger i = period; i < count; i++) {
        const double delta = close[i] - ema;
        const double move = alpha * delta;
        ema = ema + move;
        out[i] = ema;
    }
}

/// True range of bar `i` (`i >= 1`): the largest of the bar's range and its distances to the previous close.
static double LBTrueRange(LBBars bars, NSInteger i) {
    const double previousClose = bars.close[i - 1];
    double range = bars.high[i] - bars.low[i];
    const double above = fabs(bars.high[i] - previousClose);
    const double below = fabs(bars.low[i] - previousClose);
    if (above > range) {
        range = above;
    }
    if (below > range) {
        range = below;
    }
    return range;
}

void LBComputeATR(LBBars bars, double *out) {
    const NSInteger count = bars.count;
    if (count <= LBAtrPeriod) {
        return;
    }
    double sum = 0.0;
    for (NSInteger i = 1; i <= LBAtrPeriod; i++) {
        sum = sum + LBTrueRange(bars, i);
    }
    double atr = sum / (double)LBAtrPeriod;
    out[LBAtrPeriod] = atr;
    for (NSInteger i = LBAtrPeriod + 1; i < count; i++) {
        const double weighted = atr * (double)(LBAtrPeriod - 1);
        const double total = weighted + LBTrueRange(bars, i);
        atr = total / (double)LBAtrPeriod;
        out[i] = atr;
    }
}

/// RSI from the average gain and loss; 50 when nothing moved, 100 when nothing fell.
static double LBRelativeStrength(double averageGain, double averageLoss) {
    if (averageLoss == 0.0) {
        return averageGain == 0.0 ? 50.0 : 100.0;
    }
    const double ratio = averageGain / averageLoss;
    const double divisor = 1.0 + ratio;
    const double fraction = 100.0 / divisor;
    return 100.0 - fraction;
}

void LBComputeRSI(LBBars bars, NSInteger period, double *out) {
    const double *close = bars.close;
    const NSInteger count = bars.count;
    if (count <= period) {
        return;
    }
    double gainSum = 0.0;
    double lossSum = 0.0;
    for (NSInteger i = 1; i <= period; i++) {
        const double change = close[i] - close[i - 1];
        gainSum = gainSum + (change > 0.0 ? change : 0.0);
        lossSum = lossSum + (change < 0.0 ? -change : 0.0);
    }
    const double divisor = (double)period;
    const double weight = (double)(period - 1);
    double averageGain = gainSum / divisor;
    double averageLoss = lossSum / divisor;
    out[period] = LBRelativeStrength(averageGain, averageLoss);
    for (NSInteger i = period + 1; i < count; i++) {
        const double change = close[i] - close[i - 1];
        const double weightedGain = averageGain * weight;
        const double totalGain = weightedGain + (change > 0.0 ? change : 0.0);
        averageGain = totalGain / divisor;
        const double weightedLoss = averageLoss * weight;
        const double totalLoss = weightedLoss + (change < 0.0 ? -change : 0.0);
        averageLoss = totalLoss / divisor;
        out[i] = LBRelativeStrength(averageGain, averageLoss);
    }
}

void LBComputeSlope(LBBars bars, NSInteger length, double *weights, double *out) {
    const double *close = bars.close;
    const NSInteger count = bars.count;
    const double half = (double)(length - 1) / 2.0;
    for (NSInteger j = 0; j < length; j++) {
        weights[j] = (double)j - half;
    }
    const double sxx = (double)(length * (length * length - 1)) / 12.0;
    for (NSInteger i = length - 1; i < count; i++) {
        const double *window = close + (i - length + 1);
        double sum = 0.0;
        for (NSInteger j = 0; j < length; j++) {
            const double product = weights[j] * window[j];
            sum = sum + product;
        }
        const double slope = sum / sxx;
        const double relative = slope / close[i];
        out[i] = relative * 10000.0;
    }
}

void LBComputeChannel(LBBars bars, NSInteger lookback, double *highest, double *lowest) {
    const double *high = bars.high;
    const double *low = bars.low;
    const NSInteger count = bars.count;
    for (NSInteger i = lookback; i < count; i++) {
        double top = high[i - lookback];
        double bottom = low[i - lookback];
        for (NSInteger j = i - lookback + 1; j < i; j++) {
            if (high[j] > top) {
                top = high[j];
            }
            if (low[j] < bottom) {
                bottom = low[j];
            }
        }
        highest[i] = top;
        lowest[i] = bottom;
    }
}
