//! The settings grid (SPEC section 6).

const std = @import("std");
const testing = std.testing;

/// One combination of strategy parameters. The field names are the column names of the results file.
pub const Setting = struct {
    /// EMA fast period.
    fast: u32,
    /// EMA slow period.
    slow: u32,
    /// Regression window of the slope.
    slope_len: u32,
    /// Minimum slope, in hundredths of a bps per bar.
    slope_min_c: u32,
    /// Breakout lookback.
    brk: u32,
    /// RSI period.
    rsi_n: u32,
    /// RSI ceiling for longs; the floor for shorts is `100 - rsi_hi`.
    rsi_hi: u32,
    /// Stop distance, in tenths of the ATR.
    kstop_t: u32,
    /// Target distance, in tenths of the ATR.
    ktgt_t: u32,
    /// Time exit, in bars held.
    hold: u32,
};

const fast_values = [_]u32{ 5, 10, 20 };
const slow_values = [_]u32{ 50, 100, 200 };
const slope_len_values = [_]u32{ 20, 40 };
const slope_min_c_values = [_]u32{ 10, 40 };
const brk_values = [_]u32{ 20, 40 };
const rsi_n_values = [_]u32{ 9, 14 };
const rsi_hi_values = [_]u32{ 70, 80 };
const kstop_t_values = [_]u32{ 15, 25 };
const ktgt_t_values = [_]u32{ 20, 40 };
const hold_values = [_]u32{ 60, 240 };

/// Number of settings in the full grid.
pub const setting_count = fast_values.len * slow_values.len * slope_len_values.len * slope_min_c_values.len *
    brk_values.len * rsi_n_values.len * rsi_hi_values.len * kstop_t_values.len * ktgt_t_values.len * hold_values.len;

/// Generates every setting; the index in the result is the `sid`.
pub fn generate() [setting_count]Setting {
    var settings: [setting_count]Setting = undefined;
    var sid: usize = 0;
    for (fast_values) |fast| for (slow_values) |slow| {
        for (slope_len_values) |slope_len| for (slope_min_c_values) |slope_min_c| {
            for (brk_values) |brk| for (rsi_n_values) |rsi_n| for (rsi_hi_values) |rsi_hi| {
                for (kstop_t_values) |kstop_t| for (ktgt_t_values) |ktgt_t| for (hold_values) |hold| {
                    settings[sid] = .{
                        .fast = fast,
                        .slow = slow,
                        .slope_len = slope_len,
                        .slope_min_c = slope_min_c,
                        .brk = brk,
                        .rsi_n = rsi_n,
                        .rsi_hi = rsi_hi,
                        .kstop_t = kstop_t,
                        .ktgt_t = ktgt_t,
                        .hold = hold,
                    };
                    sid += 1;
                };
            };
        };
    };
    return settings;
}

test generate {
    const settings = generate();
    try testing.expectEqual(2304, settings.len);
    try testing.expectEqual(Setting{
        .fast = 5,
        .slow = 50,
        .slope_len = 20,
        .slope_min_c = 10,
        .brk = 20,
        .rsi_n = 9,
        .rsi_hi = 70,
        .kstop_t = 15,
        .ktgt_t = 20,
        .hold = 60,
    }, settings[0]);
    try testing.expectEqual(240, settings[1].hold);
    try testing.expectEqual(40, settings[2].ktgt_t);
    try testing.expectEqual(10, settings[768].fast);
    try testing.expectEqual(Setting{
        .fast = 20,
        .slow = 200,
        .slope_len = 40,
        .slope_min_c = 40,
        .brk = 40,
        .rsi_n = 14,
        .rsi_hi = 80,
        .kstop_t = 25,
        .ktgt_t = 40,
        .hold = 240,
    }, settings[2303]);
}
