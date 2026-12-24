@import XCTest;

#import "LBIndicators.h"

enum { LBTestBars = 30 };

@interface LBIndicatorTests : XCTestCase
@end

@implementation LBIndicatorTests {
    double _close[LBTestBars];
    double _high[LBTestBars];
    double _low[LBTestBars];
    double _out[LBTestBars];
    LBBars _bars;
}

/// A straight line: close = 100 + i, with a bar range of 2 around the close.
- (void)setUp {
    for (NSInteger i = 0; i < LBTestBars; i++) {
        _close[i] = 100.0 + (double)i;
        _high[i] = _close[i] + 1.0;
        _low[i] = _close[i] - 1.0;
        _out[i] = -1.0;
    }
    _bars = (LBBars){.open = _close, .high = _high, .low = _low, .close = _close, .count = LBTestBars};
}

- (void)testEMA {
    LBComputeEMA(_bars, 3, _out);
    XCTAssertEqual(_out[1], -1.0); // before the first valid index: untouched
    XCTAssertEqual(_out[2], 101.0);
    XCTAssertEqual(_out[3], 102.0); // 101 + 0.5 * (103 - 101)
    XCTAssertEqual(_out[29], 128.0);
}

- (void)testATR {
    LBComputeATR(_bars, _out);
    XCTAssertEqual(_out[13], -1.0);
    XCTAssertEqual(_out[14], 2.0);
    XCTAssertEqual(_out[29], 2.0);
    _high[15] = _close[14] + 16.0; // distance to the previous close wins: (2 * 13 + 16) / 14
    LBComputeATR(_bars, _out);
    XCTAssertEqual(_out[15], 3.0);
}

- (void)testRSI {
    LBComputeRSI(_bars, 4, _out);
    XCTAssertEqual(_out[3], -1.0);
    XCTAssertEqual(_out[4], 100.0); // no loss
    _close[5] = _close[4] - 1.0;    // gain 3/4, loss 1/4: 100 - 100 / (1 + 3)
    LBComputeRSI(_bars, 4, _out);
    XCTAssertEqual(_out[5], 75.0);
    for (NSInteger i = 0; i < LBTestBars; i++) {
        _close[i] = 7.0;
    }
    LBComputeRSI(_bars, 4, _out);
    XCTAssertEqual(_out[29], 50.0); // no move
}

- (void)testSlope {
    double weights[4];
    LBComputeSlope(_bars, 4, weights, _out);
    XCTAssertEqual(weights[0], -1.5);
    XCTAssertEqual(_out[2], -1.0);
    XCTAssertEqual(_out[3], 1.0 / 103.0 * 10000.0); // one point per bar, in bps of the close
}

- (void)testChannelExcludesTheCurrentBar {
    double lowest[LBTestBars];
    _high[2] = 500.0;
    LBComputeChannel(_bars, 5, _out, lowest);
    XCTAssertEqual(_out[4], -1.0);
    XCTAssertEqual(_out[7], 500.0);
    XCTAssertEqual(_out[8], 108.0);
    XCTAssertEqual(lowest[8], 102.0);
}

- (void)testShortSeriesAreLeftUntouched {
    double weights[40];
    _bars.count = 4;
    LBComputeEMA(_bars, 5, _out);
    LBComputeATR(_bars, _out);
    LBComputeRSI(_bars, 4, _out);
    LBComputeSlope(_bars, 40, weights, _out);
    LBComputeChannel(_bars, 20, _out, _out);
    for (NSInteger i = 0; i < LBTestBars; i++) {
        XCTAssertEqual(_out[i], -1.0);
    }
}

@end
