@import XCTest;

#import "LBFormat.h"

@interface LBFormatTests : XCTestCase
@end

@implementation LBFormatTests

- (void)testFixed6Vectors {
    XCTAssertEqualObjects(LBFormatFixed6(0.0078125), @"0.007812");
    XCTAssertEqualObjects(LBFormatFixed6(-0.0078125), @"-0.007812");
    XCTAssertEqualObjects(LBFormatFixed6(2.5e-7), @"0.000000");
    XCTAssertEqualObjects(LBFormatFixed6(-2.5e-7), @"-0.000000");
    XCTAssertEqualObjects(LBFormatFixed6(5e-7), @"0.000000");
    XCTAssertEqualObjects(LBFormatFixed6(1.5e-6), @"0.000002");
    XCTAssertEqualObjects(LBFormatFixed6(123.4567885), @"123.456789");
    XCTAssertEqualObjects(LBFormatFixed6(-0.0), @"-0.000000");
    XCTAssertEqualObjects(LBFormatFixed6(1.0 / 3.0), @"0.333333");
}

/// Multiples of 2^-7 end in a 5 at the seventh decimal when odd: exact ties, so the last digit must be even.
- (void)testFixed6TiesGoToEven {
    for (int64_t i = 1; i < 20001; i += 2) {
        const int64_t scaled = i * 78125; // i / 128 in units of 10^-7, always ending in 5
        int64_t rounded = scaled / 10;
        rounded += rounded & 1;
        NSString *expected = [NSString stringWithFormat:@"%lld.%06lld", rounded / 1000000, rounded % 1000000];
        XCTAssertEqualObjects(LBFormatFixed6((double)i / 128.0), expected);
    }
}

- (void)testHex64 {
    XCTAssertEqualObjects(LBFormatHex64(0), @"0000000000000000");
    XCTAssertEqualObjects(LBFormatHex64(0xABCDEFULL), @"0000000000abcdef");
    XCTAssertEqualObjects(LBFormatHex64(LBDoubleBits(-1.0)), @"bff0000000000000");
}

- (void)testHash {
    XCTAssertEqual(LBHashByte(LBHashOffset, 'a'), 0xaf63dc4c8601ec8cULL); // published FNV-1a value of "a"
    uint64_t expected = LBHashOffset;
    for (uint8_t byte = 1; byte <= 8; byte++) {
        expected = LBHashByte(expected, byte);
    }
    XCTAssertEqual(LBHashUInt64(LBHashOffset, 0x0807060504030201ULL), expected);
}

@end
