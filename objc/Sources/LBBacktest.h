/// The run: which units to compute, on how many threads, and the text of the results.

@import Foundation;

#import "LBCandleSeries.h"
#import "LBSimulator.h"

NS_ASSUME_NONNULL_BEGIN

/// Sums over the run units, in unit order.
typedef struct {
    NSInteger trades;
    NSInteger wins;
    double net;
    uint64_t hash; ///< FNV-1a of the unit hashes
} LBTotals;

@interface LBBacktest : NSObject

/// Number of units to run: the settings with `sid % step == 0`, times the number of symbols.
@property (nonatomic, readonly) NSInteger unitCount;

/// `series` must not be empty and `step` must be at least 1.
- (instancetype)initWithSeries:(NSArray<LBCandleSeries *> *)series
                          step:(NSInteger)step NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

/// Computes every unit and returns when all are done. One thread runs them in order on the calling thread;
/// more threads take the next unit from a shared counter (never more workers than units).
- (void)runWithThreads:(NSInteger)threads;

/// The results of the last run, summed.
- (LBTotals)totals;

/// The results file of SPEC.md section 8.1 for the last run.
- (NSData *)resultsData;

@end

NS_ASSUME_NONNULL_END
