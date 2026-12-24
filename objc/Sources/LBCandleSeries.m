#import "LBCandleSeries.h"

#import "LBError.h"

enum { LBFieldCount = 6, LBMaxPriceDigits = 15 };

/// Exact powers of ten: the only divisors used to parse a price.
static const double LBPowersOfTen[LBMaxPriceDigits + 1] = {1.0, 1e1, 1e2,  1e3,  1e4,  1e5,  1e6,  1e7,
                                                           1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15};

/// One field of a line: a slice of the file's bytes.
typedef struct {
    const char *text;
    size_t length;
} LBField;

static BOOL LBIsDigit(char c) { return c >= '0' && c <= '9'; }

BOOL LBParsePrice(const char *text, size_t length, double *value) {
    size_t i = 0;
    const BOOL negative = length > 0 && text[0] == '-';
    if (negative) {
        i++;
    }
    int64_t mantissa = 0;
    int significant = 0; // digits from the first non-zero one
    int decimals = 0;
    BOOL seenDot = NO;
    BOOL lastWasDigit = NO; // a digit is required before and after the dot
    for (; i < length; i++) {
        const char c = text[i];
        if (c == '.' && !seenDot && lastWasDigit) {
            seenDot = YES;
            lastWasDigit = NO;
            continue;
        }
        if (!LBIsDigit(c)) {
            return NO;
        }
        lastWasDigit = YES;
        mantissa = mantissa * 10 + (c - '0');
        significant += mantissa != 0;
        decimals += seenDot;
        if (significant > LBMaxPriceDigits || decimals > LBMaxPriceDigits) {
            return NO;
        }
    }
    if (!lastWasDigit) {
        return NO;
    }
    double magnitude = (double)mantissa;
    if (decimals > 0) {
        magnitude = magnitude / LBPowersOfTen[decimals];
    }
    *value = negative ? -magnitude : magnitude;
    return YES;
}

BOOL LBParseTimestamp(const char *text, size_t length, int64_t *value) {
    size_t i = 0;
    const BOOL negative = length > 0 && text[0] == '-';
    if (negative) {
        i++;
    }
    if (i == length) {
        return NO;
    }
    int64_t result = 0; // accumulated as a negative number, so that INT64_MIN fits
    for (; i < length; i++) {
        if (!LBIsDigit(text[i]) || __builtin_mul_overflow(result, 10, &result) ||
            __builtin_sub_overflow(result, text[i] - '0', &result)) {
            return NO;
        }
    }
    if (!negative && __builtin_sub_overflow(0, result, &result)) {
        return NO;
    }
    *value = result;
    return YES;
}

/// Splits a line at its commas. Returns NO unless it has exactly `LBFieldCount` fields.
static BOOL LBSplitLine(const char *line, size_t length, LBField fields[static LBFieldCount]) {
    size_t start = 0;
    int count = 0;
    for (size_t i = 0; i <= length; i++) {
        if (i < length && line[i] != ',') {
            continue;
        }
        if (count == LBFieldCount) {
            return NO;
        }
        fields[count++] = (LBField){line + start, i - start};
        start = i + 1;
    }
    return count == LBFieldCount;
}

/// Upper bound of the number of candles: the number of lines.
static NSUInteger LBCountLines(const char *bytes, size_t length) {
    NSUInteger lines = 1; // the last line may have no terminator
    for (size_t i = 0; i < length; i++) {
        lines += bytes[i] == '\n';
    }
    return lines;
}

@implementation LBCandleSeries {
    NSMutableData *_prices; // four columns of `_capacity` doubles: open, high, low, close
    NSUInteger _capacity;
    NSInteger _count;
}

- (nullable instancetype)initWithSymbol:(NSString *)symbol data:(NSData *)data error:(NSError **)error {
    self = [super init];
    if (self) {
        _symbol = [symbol copy];
        _capacity = LBCountLines(data.bytes, data.length);
        _prices = [[NSMutableData alloc] initWithLength:4 * _capacity * sizeof(double)];
        if (![self parseBytes:data.bytes length:data.length error:error]) {
            return nil;
        }
    }
    return self;
}

- (LBBars)bars {
    const double *base = _prices.bytes;
    return (LBBars){
        .open = base,
        .high = base + _capacity,
        .low = base + 2 * _capacity,
        .close = base + 3 * _capacity,
        .count = _count,
    };
}

/// Reads every line into the price columns and sets `_count`.
- (BOOL)parseBytes:(const char *)bytes length:(size_t)length error:(NSError **)error {
    double *columns = _prices.mutableBytes;
    int64_t previous = 0;
    NSInteger lineNumber = 0;
    size_t start = 0;
    while (start < length) {
        const char *line = bytes + start;
        const char *newline = memchr(line, '\n', length - start);
        size_t lineLength = newline ? (size_t)(newline - line) : length - start;
        start += lineLength + 1;
        lineNumber++;
        if (lineLength > 0 && line[lineLength - 1] == '\r') {
            lineLength--;
        }
        if (lineLength == 0) {
            continue;
        }
        int64_t timestamp = 0;
        NSString *problem = [self parseLine:line length:lineLength into:columns timestamp:&timestamp];
        if (!problem && _count > 0 && timestamp <= previous) {
            problem = @"timestamp is not increasing";
        }
        if (problem) {
            if (error) {
                *error = LBMakeError(LBErrorMalformedCandle, @"%@ line %ld: %@", _symbol, (long)lineNumber,
                                     problem);
            }
            return NO;
        }
        previous = timestamp;
        _count++;
    }
    return YES;
}

/// Parses one line into row `_count` of the columns. Returns nil, or what is wrong with the line.
- (nullable NSString *)parseLine:(const char *)line
                          length:(size_t)length
                            into:(double *)columns
                       timestamp:(int64_t *)timestamp {
    LBField fields[LBFieldCount];
    if (!LBSplitLine(line, length, fields)) {
        return @"expected 6 comma-separated fields";
    }
    if (!LBParseTimestamp(fields[0].text, fields[0].length, timestamp)) {
        return @"bad timestamp";
    }
    for (NSUInteger column = 0; column < 4; column++) {
        const LBField field = fields[column + 1];
        if (!LBParsePrice(field.text, field.length, &columns[column * _capacity + (NSUInteger)_count])) {
            return @"bad price";
        }
    }
    return fields[5].length > 0 ? nil : @"empty volume";
}

/// The regular `*.csv` files of a directory, sorted by file name in byte order.
+ (nullable NSArray<NSURL *> *)candleFilesInDirectory:(NSURL *)directory error:(NSError **)error {
    NSArray<NSURL *> *entries =
        [NSFileManager.defaultManager contentsOfDirectoryAtURL:directory
                                    includingPropertiesForKeys:@[ NSURLIsRegularFileKey ]
                                                       options:0
                                                         error:error];
    if (!entries) {
        return nil;
    }
    NSMutableArray<NSURL *> *files = [NSMutableArray array];
    for (NSURL *entry in entries) {
        NSNumber *isRegular = nil;
        if (![entry getResourceValue:&isRegular forKey:NSURLIsRegularFileKey error:error]) {
            return nil;
        }
        if (isRegular.boolValue && [entry.lastPathComponent hasSuffix:@".csv"]) {
            [files addObject:entry];
        }
    }
    [files sortUsingComparator:^NSComparisonResult(NSURL *a, NSURL *b) {
        const int order = strcmp(a.fileSystemRepresentation, b.fileSystemRepresentation);
        return order < 0 ? NSOrderedAscending : (order > 0 ? NSOrderedDescending : NSOrderedSame);
    }];
    return files;
}

+ (nullable NSArray<LBCandleSeries *> *)seriesInDirectory:(NSURL *)directory error:(NSError **)error {
    NSArray<NSURL *> *files = [self candleFilesInDirectory:directory error:error];
    if (!files) {
        return nil;
    }
    if (files.count == 0) {
        if (error) {
            *error = LBMakeError(LBErrorNoCandleFiles, @"no .csv file in %@", directory.path);
        }
        return nil;
    }
    NSMutableArray<LBCandleSeries *> *all = [NSMutableArray arrayWithCapacity:files.count];
    for (NSURL *file in files) {
        NSData *data = [NSData dataWithContentsOfURL:file options:0 error:error];
        if (!data) {
            return nil;
        }
        NSString *symbol = file.lastPathComponent.stringByDeletingPathExtension;
        LBCandleSeries *series = [[LBCandleSeries alloc] initWithSymbol:symbol data:data error:error];
        if (!series) {
            return nil;
        }
        [all addObject:series];
    }
    return all;
}

@end
