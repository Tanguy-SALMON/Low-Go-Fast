/// The candles of one symbol, and the loader of SPEC.md section 3.

@import Foundation;

NS_ASSUME_NONNULL_BEGIN

/// Borrowed, read-only view of a series' price columns. Valid as long as the series that returned it.
typedef struct {
    const double *open;
    const double *high;
    const double *low;
    const double *close;
    NSInteger count;
} LBBars;

/// Parses `[-]digits[.digits]` (at most 15 significant digits) exactly: integer digits, then one division.
/// Returns NO on any other text.
BOOL LBParsePrice(const char *text, size_t length, double *value);

/// Parses a signed decimal 64-bit integer. Returns NO on a bad character or an overflow.
BOOL LBParseTimestamp(const char *text, size_t length, int64_t *value);

/// Immutable once created, so it can be read from any thread.
@interface LBCandleSeries : NSObject

@property (nonatomic, readonly, copy) NSString *symbol;
@property (nonatomic, readonly) LBBars bars;

/// Parses the bytes of one candle file; nil and an error at the first line that breaks the format.
- (nullable instancetype)initWithSymbol:(NSString *)symbol
                                   data:(NSData *)data
                                  error:(NSError **)error NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

/// Loads every regular `*.csv` file of a directory, sorted by file name in byte order.
+ (nullable NSArray<LBCandleSeries *> *)seriesInDirectory:(NSURL *)directory error:(NSError **)error;

@end

NS_ASSUME_NONNULL_END
