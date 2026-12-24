#import "LBSimulator.h"

#import "LBFormat.h"
#import "LBIndicators.h"

/// Cost of a round trip: 3 bps fee and 2 bps slippage per side.
static const double LBRoundTripCostBps = 10.0;

/// Number of scratch columns of `LBIndicatorSet`, and room for the weights of the longest regression window.
enum { LBColumnCount = 7, LBMaxSlopeLength = 40 };

/// Position side; `LBSideLong` and `LBSideShort` are also the side bytes of the trade hash.
typedef NS_ENUM(uint8_t, LBSide) { LBSideFlat = 0, LBSideLong = 1, LBSideShort = 2 };

/// The indicator columns of one unit.
typedef struct {
    double *emaFast;
    double *emaSlow;
    double *atr;
    double *rsi;
    double *slope;
    double *highest;
    double *lowest;
} LBIndicatorSet;

/// The thresholds of a setting, converted to f64 once.
typedef struct {
    double slopeMin;
    double rsiCeiling;
    double rsiFloor;
    double stopFactor;
    double targetFactor;
} LBThresholds;

/// An open position, or a flat one when `side` is `LBSideFlat`.
typedef struct {
    LBSide side;
    NSInteger entryIndex;
    double entry;
    double stop;
    double target;
} LBPosition;

static LBThresholds LBMakeThresholds(LBSetting setting) {
    return (LBThresholds){
        .slopeMin = (double)setting.slopeMinCenti / 100.0,
        .rsiCeiling = (double)setting.rsiHigh,
        .rsiFloor = (double)(100 - setting.rsiHigh),
        .stopFactor = (double)setting.stopTenths / 10.0,
        .targetFactor = (double)setting.targetTenths / 10.0,
    };
}

/// First bar at which every indicator of the setting is valid.
static NSInteger LBWarmUp(LBSetting setting) {
    NSInteger warm = MAX(setting.slow - 1, setting.fast - 1);
    warm = MAX(warm, LBAtrPeriod);
    warm = MAX(warm, setting.rsiPeriod);
    warm = MAX(warm, setting.slopeLength - 1);
    return MAX(warm, setting.breakout);
}

/// Looks for an exit of the open position on bar `t`, stop before target before time. Returns YES and the
/// price.
static BOOL LBFindExit(const LBPosition *position, LBBars bars, NSInteger t, NSInteger hold, double *price) {
    const double open = bars.open[t];
    const double stop = position->stop;
    const double target = position->target;
    const BOOL isLong = position->side == LBSideLong;
    if (isLong ? open <= stop : open >= stop) {
        *price = open;
    } else if (isLong ? bars.low[t] <= stop : bars.high[t] >= stop) {
        *price = stop;
    } else if (isLong ? open >= target : open <= target) {
        *price = open;
    } else if (isLong ? bars.high[t] >= target : bars.low[t] <= target) {
        *price = target;
    } else if (t - position->entryIndex + 1 >= hold || t == bars.count - 1) {
        *price = bars.close[t];
    } else {
        return NO;
    }
    return YES;
}

/// Adds the trade closed at `price` on bar `t` to the result.
static void LBBookTrade(LBUnitResult *result, const LBPosition *position, NSInteger t, double price) {
    const double entry = position->entry;
    const double difference = position->side == LBSideLong ? price - entry : entry - price;
    const double relative = difference / entry;
    const double gross = relative * 10000.0;
    const double net = gross - LBRoundTripCostBps;
    result->trades += 1;
    result->wins += net > 0.0;
    result->net = result->net + net;
    uint64_t hash = LBHashUInt64(result->hash, (uint64_t)position->entryIndex);
    hash = LBHashUInt64(hash, (uint64_t)t);
    result->hash = LBHashByte(hash, position->side);
}

/// The side signalled at the close of bar `t`, from values known at that close.
static LBSide LBSignal(const LBIndicatorSet *ind, const LBThresholds *limits, double close, NSInteger t) {
    const double fast = ind->emaFast[t];
    const double slow = ind->emaSlow[t];
    const double slope = ind->slope[t];
    const double rsi = ind->rsi[t];
    if (fast > slow && slope > limits->slopeMin && rsi < limits->rsiCeiling && close > ind->highest[t]) {
        return LBSideLong;
    }
    if (fast < slow && slope < -limits->slopeMin && rsi > limits->rsiFloor && close < ind->lowest[t]) {
        return LBSideShort;
    }
    return LBSideFlat;
}

/// The position filled at the open of bar `index`, with its stop and target set from the signal bar's ATR.
static LBPosition LBOpenPosition(LBSide side, NSInteger index, double entry, double atr,
                                 const LBThresholds *limits) {
    const double stopDistance = limits->stopFactor * atr;
    const double targetDistance = limits->targetFactor * atr;
    const BOOL isLong = side == LBSideLong;
    return (LBPosition){
        .side = side,
        .entryIndex = index,
        .entry = entry,
        .stop = isLong ? entry - stopDistance : entry + stopDistance,
        .target = isLong ? entry + targetDistance : entry - targetDistance,
    };
}

/// Walks the bars once: first manage the open position, then look for a signal filled at the next open.
static LBUnitResult LBSimulate(LBBars bars, LBSetting setting, const LBIndicatorSet *ind) {
    const LBThresholds limits = LBMakeThresholds(setting);
    const NSInteger warm = LBWarmUp(setting);
    const NSInteger count = bars.count;
    LBUnitResult result = {.hash = LBHashOffset};
    LBPosition position = {.side = LBSideFlat};
    for (NSInteger t = 0; t < count; t++) {
        if (position.side != LBSideFlat) {
            double price = 0.0;
            if (LBFindExit(&position, bars, t, setting.hold, &price)) {
                LBBookTrade(&result, &position, t, price);
                position.side = LBSideFlat;
            }
        }
        if (position.side == LBSideFlat && t >= warm && t <= count - 2 && ind->atr[t] > 0.0) {
            const LBSide side = LBSignal(ind, &limits, bars.close[t], t);
            if (side != LBSideFlat) {
                position = LBOpenPosition(side, t + 1, bars.open[t + 1], ind->atr[t], &limits);
            }
        }
    }
    return result;
}

@implementation LBSimulator {
    NSMutableData *_scratch; // LBColumnCount columns of `_capacity` doubles
    NSInteger _capacity;
}

- (instancetype)initWithCapacity:(NSInteger)capacity {
    self = [super init];
    if (self) {
        _capacity = capacity;
        _scratch =
            [[NSMutableData alloc] initWithLength:LBColumnCount * (NSUInteger)capacity * sizeof(double)];
    }
    return self;
}

- (LBUnitResult)runSetting:(LBSetting)setting onBars:(LBBars)bars {
    NSParameterAssert(bars.count <= _capacity);
    NSParameterAssert(setting.slopeLength <= LBMaxSlopeLength);
    double *base = _scratch.mutableBytes;
    const LBIndicatorSet ind = {
        .emaFast = base,
        .emaSlow = base + _capacity,
        .atr = base + 2 * _capacity,
        .rsi = base + 3 * _capacity,
        .slope = base + 4 * _capacity,
        .highest = base + 5 * _capacity,
        .lowest = base + 6 * _capacity,
    };
    double weights[LBMaxSlopeLength];
    LBComputeEMA(bars, setting.fast, ind.emaFast);
    LBComputeEMA(bars, setting.slow, ind.emaSlow);
    LBComputeATR(bars, ind.atr);
    LBComputeRSI(bars, setting.rsiPeriod, ind.rsi);
    LBComputeSlope(bars, setting.slopeLength, weights, ind.slope);
    LBComputeChannel(bars, setting.breakout, ind.highest, ind.lowest);
    return LBSimulate(bars, setting, &ind);
}

@end
