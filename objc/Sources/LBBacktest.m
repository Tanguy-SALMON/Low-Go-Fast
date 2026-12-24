#import "LBBacktest.h"

#import <stdatomic.h>

#import "LBFormat.h"
#import "LBSetting.h"

static NSString *const LBResultsHeader = @"sid,symbol,fast,slow,slope_len,slope_min_c,brk,rsi_n,rsi_hi,kstop_"
                                         @"t,ktgt_t,hold,trades,wins,net_bps,net_bits,"
                                         @"hash\n";

@implementation LBBacktest {
    NSArray<LBCandleSeries *> *_series;
    NSInteger _step;
    NSInteger _capacity;     // bars of the longest series
    NSMutableData *_results; // one LBUnitResult per run unit, in unit order
    atomic_long _nextUnit;   // next unit to hand to a worker
}

- (instancetype)initWithSeries:(NSArray<LBCandleSeries *> *)series step:(NSInteger)step {
    NSParameterAssert(series.count > 0);
    NSParameterAssert(step >= 1);
    self = [super init];
    if (self) {
        _series = [series copy];
        _step = step;
        for (LBCandleSeries *one in series) {
            _capacity = MAX(_capacity, one.bars.count);
        }
        const NSInteger settings = (LBGridSize - 1) / step + 1;
        _unitCount = settings * (NSInteger)series.count;
        _results = [[NSMutableData alloc] initWithLength:(NSUInteger)_unitCount * sizeof(LBUnitResult)];
    }
    return self;
}

/// The setting of run unit `index`. Its symbol is `index % _series.count`.
- (LBSetting)settingOfUnit:(NSInteger)index {
    return LBSettingAtIndex(index / (NSInteger)_series.count * _step);
}

/// The candle series of run unit `index`.
- (LBCandleSeries *)seriesOfUnit:(NSInteger)index {
    return _series[(NSUInteger)index % _series.count];
}

/// Body of one worker: takes units until none is left and writes each result into its own slot.
- (void)drainUnitsInto:(LBUnitResult *)results {
    LBSimulator *simulator = [[LBSimulator alloc] initWithCapacity:_capacity];
    for (;;) {
        const NSInteger index = atomic_fetch_add_explicit(&_nextUnit, 1, memory_order_relaxed);
        if (index >= _unitCount) {
            return;
        }
        results[index] = [simulator runSetting:[self settingOfUnit:index]
                                        onBars:[self seriesOfUnit:index].bars];
    }
}

- (void)runWithThreads:(NSInteger)threads {
    NSParameterAssert(threads >= 1);
    LBUnitResult *results = _results.mutableBytes;
    atomic_store(&_nextUnit, 0);
    if (threads == 1) {
        [self drainUnitsInto:results];
        return;
    }
    dispatch_group_t group = dispatch_group_create();
    const NSInteger workers = MIN(threads, _unitCount);
    for (NSInteger i = 0; i < workers; i++) {
        dispatch_group_enter(group);
        NSThread *thread = [[NSThread alloc] initWithBlock:^{
            @autoreleasepool {
                [self drainUnitsInto:results];
            }
            dispatch_group_leave(group);
        }];
        thread.name = [NSString stringWithFormat:@"langbench.worker.%ld", (long)i];
        thread.qualityOfService = NSQualityOfServiceUserInitiated;
        [thread start];
    }
    dispatch_group_wait(group, DISPATCH_TIME_FOREVER);
}

- (LBTotals)totals {
    const LBUnitResult *results = _results.bytes;
    LBTotals totals = {.hash = LBHashOffset};
    for (NSInteger i = 0; i < _unitCount; i++) {
        totals.trades += results[i].trades;
        totals.wins += results[i].wins;
        totals.net = totals.net + results[i].net;
        totals.hash = LBHashUInt64(totals.hash, results[i].hash);
    }
    return totals;
}

/// One line of the results file, newline included.
- (NSString *)lineOfUnit:(NSInteger)index result:(LBUnitResult)result {
    const LBSetting s = [self settingOfUnit:index];
    return [NSString stringWithFormat:@"%ld,%@,%ld,%ld,%ld,%ld,%ld,%ld,%ld,%ld,%ld,%ld,%ld,%ld,%@,%@,%@\n",
                                      s.sid, [self seriesOfUnit:index].symbol, s.fast, s.slow, s.slopeLength,
                                      s.slopeMinCenti, s.breakout, s.rsiPeriod, s.rsiHigh, s.stopTenths,
                                      s.targetTenths, s.hold, result.trades, result.wins,
                                      LBFormatFixed6(result.net), LBFormatHex64(LBDoubleBits(result.net)),
                                      LBFormatHex64(result.hash)];
}

- (NSData *)resultsData {
    const LBUnitResult *results = _results.bytes;
    NSMutableString *text = [NSMutableString stringWithString:LBResultsHeader];
    for (NSInteger i = 0; i < _unitCount; i++) {
        @autoreleasepool {
            [text appendString:[self lineOfUnit:i result:results[i]]];
        }
    }
    return (NSData *)[text dataUsingEncoding:NSUTF8StringEncoding];
}

@end
