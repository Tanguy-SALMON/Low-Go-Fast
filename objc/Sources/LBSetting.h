/// One strategy setting and the full grid of SPEC.md section 6.

@import Foundation;

NS_ASSUME_NONNULL_BEGIN

/// The ten parameters of a setting, in grid order, with the units of the specification.
typedef struct {
    NSInteger sid;           ///< position in the full grid
    NSInteger fast;          ///< EMA fast period
    NSInteger slow;          ///< EMA slow period
    NSInteger slopeLength;   ///< regression window
    NSInteger slopeMinCenti; ///< minimum slope, hundredths of a bps per bar
    NSInteger breakout;      ///< breakout lookback
    NSInteger rsiPeriod;     ///< RSI period
    NSInteger rsiHigh;       ///< RSI ceiling for longs (floor for shorts: 100 - rsiHigh)
    NSInteger stopTenths;    ///< stop, tenths of ATR
    NSInteger targetTenths;  ///< target, tenths of ATR
    NSInteger hold;          ///< time exit, bars held
} LBSetting;

/// Number of settings of the full grid.
enum { LBGridSize = 2304 };

/// The setting at position `sid` (0 to `LBGridSize - 1`): the first field varies slowest, `hold` fastest.
LBSetting LBSettingAtIndex(NSInteger sid);

NS_ASSUME_NONNULL_END
