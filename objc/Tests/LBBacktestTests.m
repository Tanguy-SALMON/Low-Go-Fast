@import XCTest;

#import "LBBacktest.h"
#import "LBFormat.h"
#import "LBSetting.h"

@interface LBBacktestTests : XCTestCase
@end

@implementation LBBacktestTests

/// Flat bars at 100 (range 99 to 101, ATR 2) with a breakout close of 110 at `breakout`; the bar after opens
/// at 110. Every later bar stays at 110 (range 109 to 111) except where `edit` changes it.
- (LBUnitResult)runBreakoutWithLastRange:(double)lastHigh low:(double)lastLow {
    enum { count = 64, breakout = 60 };
    double open[count], high[count], low[count], close[count];
    for (NSInteger i = 0; i < count; i++) {
        const double level = i <= breakout ? 100.0 : 110.0;
        open[i] = close[i] = level;
        high[i] = level + 1.0;
        low[i] = level - 1.0;
    }
    close[breakout] = high[breakout] = 110.0;
    high[count - 2] = lastHigh;
    low[count - 2] = lastLow;
    LBSetting setting = LBSettingAtIndex(0);
    setting.rsiHigh = 101; // the jump after flat closes has an RSI of 100: let it through
    LBSimulator *simulator = [[LBSimulator alloc] initWithCapacity:count];
    return [simulator runSetting:setting onBars:(LBBars){open, high, low, close, count}];
}

- (uint64_t)hashOfTradeFrom:(uint64_t)entry to:(uint64_t)exit side:(uint8_t)side {
    return LBHashByte(LBHashUInt64(LBHashUInt64(LBHashOffset, entry), exit), side);
}

- (void)testPositionIsClosedOnTheLastBar {
    const LBUnitResult result = [self runBreakoutWithLastRange:111.0 low:109.0];
    XCTAssertEqual(result.trades, 1);
    XCTAssertEqual(result.wins, 0);
    XCTAssertEqual(result.net, -10.0); // filled and closed at 110: the costs only
    XCTAssertEqual(result.hash, [self hashOfTradeFrom:61 to:63 side:1]);
}

- (void)testStopIsCheckedBeforeTarget {
    const LBUnitResult both = [self runBreakoutWithLastRange:200.0 low:50.0];
    XCTAssertEqual(both.hash, [self hashOfTradeFrom:61 to:62 side:1]);
    XCTAssertLessThan(both.net, -10.0);
    const LBUnitResult target = [self runBreakoutWithLastRange:200.0 low:109.0];
    XCTAssertEqual(target.hash, [self hashOfTradeFrom:61 to:62 side:1]);
    XCTAssertEqual(target.wins, 1);
}

- (void)testGridOrder {
    const LBSetting first = LBSettingAtIndex(0);
    XCTAssertEqual(first.fast, 5);
    XCTAssertEqual(first.hold, 60);
    XCTAssertEqual(LBSettingAtIndex(1).hold, 240);
    XCTAssertEqual(LBSettingAtIndex(2).targetTenths, 40);
    XCTAssertEqual(LBSettingAtIndex(256).slow, 100);
    const LBSetting last = LBSettingAtIndex(LBGridSize - 1);
    XCTAssertEqual(last.fast, 20);
    XCTAssertEqual(last.slow, 200);
    XCTAssertEqual(last.slopeLength, 40);
}

- (void)testOutputDoesNotDependOnThreads {
    NSMutableString *text = [NSMutableString string];
    int64_t price = 10000; // a deterministic zigzag of 60-bar trends, in cents
    for (int64_t i = 0; i < 1500; i++) {
        const int64_t step =
            i % 2 == 0 ? 30 : -12; // two steps forward, one back: a trend with a moderate RSI
        price += (i / 60) % 2 == 0 ? step : -step;
        [text appendFormat:@"%lld,%lld.%02lld,%lld.%02lld,%lld.%02lld,%lld.%02lld,1\n", i * 60, price / 100,
                           price % 100, (price + 9) / 100, (price + 9) % 100, (price - 9) / 100,
                           (price - 9) % 100, (price + 3) / 100, (price + 3) % 100];
    }
    NSError *error = nil;
    LBCandleSeries *series =
        [[LBCandleSeries alloc] initWithSymbol:@"ZIG"
                                          data:(NSData *)[text dataUsingEncoding:NSUTF8StringEncoding]
                                         error:&error];
    XCTAssertNotNil(series, @"%@", error);
    LBBacktest *single = [[LBBacktest alloc] initWithSeries:@[ series, series ] step:100];
    LBBacktest *parallel = [[LBBacktest alloc] initWithSeries:@[ series, series ] step:100];
    XCTAssertEqual(single.unitCount, 48); // floor(2303 / 100) + 1 settings, two symbols
    [single runWithThreads:1];
    [parallel runWithThreads:7];
    XCTAssertGreaterThan([single totals].trades, 0);
    XCTAssertEqualObjects([single resultsData], [parallel resultsData]);
}

@end
