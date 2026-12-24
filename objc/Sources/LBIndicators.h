/// The indicators of SPEC.md section 4, as plain C kernels over f64 arrays.
///
/// Every function fills `out[i]` from its first valid index to `count - 1` and leaves the earlier entries
/// untouched; a series too short for the period leaves `out` untouched. Each statement is one rounded
/// operation, in the order the specification gives: do not merge or reorder them.

@import Foundation;

#import "LBCandleSeries.h"

NS_ASSUME_NONNULL_BEGIN

/// Period of the Wilder average true range.
enum { LBAtrPeriod = 14 };

/// Exponential moving average of the closes, seeded with a simple mean. First valid index: `period - 1`.
void LBComputeEMA(LBBars bars, NSInteger period, double *out);

/// Wilder average true range over 14 bars. First valid index: 14.
void LBComputeATR(LBBars bars, double *out);

/// Wilder relative strength index of the closes. First valid index: `period`.
void LBComputeRSI(LBBars bars, NSInteger period, double *out);

/// Linear-regression slope of the closes in bps of the close per bar, summed directly for every bar.
/// `weights` is scratch space for `length` values. First valid index: `length - 1`.
void LBComputeSlope(LBBars bars, NSInteger length, double *weights, double *out);

/// Highest high and lowest low of the previous `lookback` bars (the bar itself excluded), scanned directly
/// for every bar. First valid index: `lookback`.
void LBComputeChannel(LBBars bars, NSInteger lookback, double *highest, double *lowest);

NS_ASSUME_NONNULL_END
