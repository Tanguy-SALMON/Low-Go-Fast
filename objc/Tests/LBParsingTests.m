@import XCTest;

#import "LBCandleSeries.h"
#import "LBError.h"

@interface LBParsingTests : XCTestCase
@end

@implementation LBParsingTests

/// Parses a candle file given as text.
- (nullable LBCandleSeries *)parse:(NSString *)text error:(NSError **)error {
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
    return [[LBCandleSeries alloc] initWithSymbol:@"TEST" data:data error:error];
}

- (void)testPricesAreExact {
    const struct {
        const char *text;
        double value;
    } cases[] = {{"0.1902", 0.1902},
                 {"78205.42", 78205.42},
                 {"-1.5", -1.5},
                 {"100", 100.0},
                 {"0.07464", 0.07464},
                 {"123456789.012345", 123456789.012345},
                 {"000.500", 0.5},
                 {"0", 0.0},
                 {"0.000000000000001", 1e-15}};
    for (size_t i = 0; i < sizeof cases / sizeof cases[0]; i++) {
        double value = 0.0;
        XCTAssertTrue(LBParsePrice(cases[i].text, strlen(cases[i].text), &value), @"%s", cases[i].text);
        XCTAssertEqual(value, cases[i].value, @"%s", cases[i].text);
    }
}

- (void)testBadPricesAreRejected {
    const char *cases[] = {
        "", "-", ".", "1.", ".5", "1.2.3", "1e5", "+1", " 1", "1 ", "nan", "--1", "1234567890.123456"};
    for (size_t i = 0; i < sizeof cases / sizeof cases[0]; i++) {
        double value = 0.0;
        XCTAssertFalse(LBParsePrice(cases[i], strlen(cases[i]), &value), @"'%s'", cases[i]);
    }
}

- (void)testTimestamps {
    int64_t value = 0;
    XCTAssertTrue(LBParseTimestamp("-9223372036854775808", 20, &value));
    XCTAssertEqual(value, INT64_MIN);
    XCTAssertTrue(LBParseTimestamp("9223372036854775807", 19, &value));
    XCTAssertEqual(value, INT64_MAX);
    XCTAssertFalse(LBParseTimestamp("9223372036854775808", 19, &value));
    XCTAssertFalse(LBParseTimestamp("", 0, &value));
    XCTAssertFalse(LBParseTimestamp("-", 1, &value));
    XCTAssertFalse(LBParseTimestamp("12a", 3, &value));
}

- (void)testSeriesAcceptsCarriageReturnsEmptyLinesAndMissingLastNewline {
    NSError *error = nil;
    LBCandleSeries *series = [self parse:@"-60,1,4,0.5,2,9\r\n\n60,2,5,1.5,3,8" error:&error];
    XCTAssertNotNil(series, @"%@", error);
    const LBBars bars = series.bars;
    XCTAssertEqual(bars.count, 2);
    XCTAssertEqual(bars.open[1], 2.0);
    XCTAssertEqual(bars.high[0], 4.0);
    XCTAssertEqual(bars.low[1], 1.5);
    XCTAssertEqual(bars.close[0], 2.0);
}

- (void)testMalformedLinesAreErrors {
    NSArray<NSString *> *cases = @[
        @"60,1,1,1,1\n", @"60,1,1,1,1,1,1\n", @"60,1,1,1,1,\n", @"60,1,x,1,1,1\n", @"t,1,1,1,1,1\n", @" \n",
        @"60,1,1,1,1,1\n60,1,1,1,1,1\n", @"60,1,1,1,1,1\n0,1,1,1,1,1\n"
    ];
    for (NSString *text in cases) {
        NSError *error = nil;
        XCTAssertNil([self parse:text error:&error], @"%@", text);
        XCTAssertEqualObjects(error.domain, LBErrorDomain);
        XCTAssertEqual(error.code, LBErrorMalformedCandle);
    }
}

- (void)testDirectoryIsFilteredAndSorted {
    NSFileManager *files = NSFileManager.defaultManager;
    NSURL *directory = [files.temporaryDirectory URLByAppendingPathComponent:NSUUID.UUID.UUIDString
                                                                 isDirectory:YES];
    XCTAssertTrue([files createDirectoryAtURL:(NSURL *)[directory URLByAppendingPathComponent:@"D.csv"]
                  withIntermediateDirectories:YES
                                   attributes:nil
                                        error:nil]);
    [self addTeardownBlock:^{
        [files removeItemAtURL:directory error:nil];
    }];
    NSError *error = nil;
    XCTAssertNil([LBCandleSeries seriesInDirectory:directory error:&error]);
    XCTAssertEqual(error.code, LBErrorNoCandleFiles);

    NSData *line = [@"60,1,1,1,1,1\n" dataUsingEncoding:NSUTF8StringEncoding];
    for (NSString *name in @[ @"b.csv", @"C.csv", @"A.csv", @"notes.txt" ]) {
        XCTAssertTrue([line writeToURL:(NSURL *)[directory URLByAppendingPathComponent:name] atomically:NO]);
    }
    NSArray<LBCandleSeries *> *series = [LBCandleSeries seriesInDirectory:directory error:&error];
    XCTAssertEqualObjects([series valueForKey:@"symbol"], (@[ @"A", @"C", @"b" ]));
}

@end
