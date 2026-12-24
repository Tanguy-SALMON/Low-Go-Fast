/// The strategy simulation of SPEC.md section 5: one symbol, one setting.

@import Foundation;

#import "LBCandleSeries.h"
#import "LBSetting.h"

NS_ASSUME_NONNULL_BEGIN

/// What one unit produces.
typedef struct {
    NSInteger trades;
    NSInteger wins;
    double net;    ///< sum of the trades' net returns, bps
    uint64_t hash; ///< FNV-1a of the trades (entry index, exit index, side)
} LBUnitResult;

/// Runs units one at a time. It owns the scratch arrays of the indicators, which are recomputed from the
/// candles for every unit. Not thread-safe: use one simulator per worker.
@interface LBSimulator : NSObject

/// Allocates scratch space for series of at most `capacity` bars.
- (instancetype)initWithCapacity:(NSInteger)capacity NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

/// Recomputes every indicator, then simulates the setting. `bars.count` must not exceed the capacity.
- (LBUnitResult)runSetting:(LBSetting)setting onBars:(LBBars)bars;

@end

NS_ASSUME_NONNULL_END
