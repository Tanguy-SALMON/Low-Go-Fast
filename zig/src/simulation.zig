//! The trade simulation of one setting on one symbol (SPEC section 5).

const std = @import("std");
const Allocator = std.mem.Allocator;
const Fnv1a = std.hash.Fnv1a_64;
const assert = std.debug.assert;
const testing = std.testing;

const Candle = @import("candles.zig").Candle;
const CandleList = @import("candles.zig").CandleList;
const Setting = @import("grid.zig").Setting;
const indicators = @import("indicators.zig");

/// Round-trip cost of a trade: 3 bps fee and 2 bps slippage on each of the two sides.
const cost_bps = 10.0;

/// Direction of a position; the value is the byte that goes into the trade hash.
const Side = enum(u8) { long = 1, short = 2 };

/// Result of one unit.
pub const Outcome = struct {
    trades: u32 = 0,
    wins: u32 = 0,
    /// Sum of the net results of the trades, in bps.
    net_bps: f64 = 0.0,
    /// FNV-1a hash of the trades.
    hash: u64 = Fnv1a.hash(""),
};

/// Indicator arrays of one worker, reused from unit to unit and recomputed for each.
pub const Scratch = struct {
    ema_fast: []f64,
    ema_slow: []f64,
    atr: []f64,
    rsi: []f64,
    slope: []f64,
    highest: []f64,
    lowest: []f64,
    /// The single allocation behind the arrays above.
    storage: []f64,

    const array_count = 7;

    /// Allocates arrays for up to `capacity` candles.
    pub fn init(gpa: Allocator, capacity: usize) Allocator.Error!Scratch {
        return fromStorage(try gpa.alloc(f64, array_count * capacity), capacity);
    }

    pub fn deinit(scratch: *Scratch, gpa: Allocator) void {
        gpa.free(scratch.storage);
        scratch.* = undefined;
    }

    /// Returns the same arrays cut to `len` values each.
    fn sized(scratch: Scratch, len: usize) Scratch {
        return fromStorage(scratch.storage, len);
    }

    fn fromStorage(storage: []f64, len: usize) Scratch {
        return .{
            .ema_fast = storage[0 * len ..][0..len],
            .ema_slow = storage[1 * len ..][0..len],
            .atr = storage[2 * len ..][0..len],
            .rsi = storage[3 * len ..][0..len],
            .slope = storage[4 * len ..][0..len],
            .highest = storage[5 * len ..][0..len],
            .lowest = storage[6 * len ..][0..len],
            .storage = storage,
        };
    }

    /// Computes every indicator of `setting` from the candles.
    fn compute(scratch: Scratch, candles: CandleList.Slice, setting: Setting) void {
        const highs = candles.items(.high);
        const lows = candles.items(.low);
        const closes = candles.items(.close);
        indicators.ema(scratch.ema_fast, closes, setting.fast);
        indicators.ema(scratch.ema_slow, closes, setting.slow);
        indicators.atr(scratch.atr, highs, lows, closes);
        indicators.rsi(scratch.rsi, closes, setting.rsi_n);
        indicators.slope(scratch.slope, closes, setting.slope_len);
        indicators.channel(scratch.highest, scratch.lowest, highs, lows, setting.brk);
    }
};

/// The parameters of a setting in the units used by the simulation.
const Rules = struct {
    slope_min: f64,
    rsi_high: f64,
    rsi_low: f64,
    stop_atrs: f64,
    target_atrs: f64,
    hold: usize,
    /// First bar on which every indicator is valid.
    warm_up: usize,

    fn init(setting: Setting) Rules {
        return .{
            .slope_min = @as(f64, @floatFromInt(setting.slope_min_c)) / 100.0,
            .rsi_high = @floatFromInt(setting.rsi_hi),
            .rsi_low = @floatFromInt(100 - setting.rsi_hi),
            .stop_atrs = @as(f64, @floatFromInt(setting.kstop_t)) / 10.0,
            .target_atrs = @as(f64, @floatFromInt(setting.ktgt_t)) / 10.0,
            .hold = setting.hold,
            .warm_up = @max(
                setting.slow - 1,
                setting.fast - 1,
                indicators.atr_period,
                setting.rsi_n,
                setting.slope_len - 1,
                setting.brk,
            ),
        };
    }

    /// Signal at the close of bar `t`, from the values of bar `t` only.
    fn signal(rules: Rules, scratch: Scratch, close: f64, t: usize) ?Side {
        const fast = scratch.ema_fast[t];
        const slow = scratch.ema_slow[t];
        const slope = scratch.slope[t];
        const rsi = scratch.rsi[t];
        if (fast > slow and slope > rules.slope_min and rsi < rules.rsi_high and close > scratch.highest[t]) {
            return .long;
        }
        if (fast < slow and slope < -rules.slope_min and rsi > rules.rsi_low and close < scratch.lowest[t]) {
            return .short;
        }
        return null;
    }
};

/// An open position.
const Position = struct {
    side: Side,
    /// Bar of the entry fill, at its open.
    entry_index: usize,
    entry: f64,
    stop: f64,
    target: f64,

    /// Opens a position at the price `entry`, with the stop and the target set from the ATR of the signal bar.
    fn open(rules: Rules, side: Side, entry_index: usize, entry: f64, atr: f64) Position {
        const stop_distance = rules.stop_atrs * atr;
        const target_distance = rules.target_atrs * atr;
        return .{
            .side = side,
            .entry_index = entry_index,
            .entry = entry,
            .stop = switch (side) {
                .long => entry - stop_distance,
                .short => entry + stop_distance,
            },
            .target = switch (side) {
                .long => entry + target_distance,
                .short => entry - target_distance,
            },
        };
    }

    /// Price at which `candle` hits the stop or the target, if any. The stop comes first: when a bar touches both, the
    /// trade is a loss. A bar that opens beyond a level fills at its open.
    fn barrierExit(position: Position, candle: Candle) ?f64 {
        switch (position.side) {
            .long => {
                if (candle.open <= position.stop) return candle.open;
                if (candle.low <= position.stop) return position.stop;
                if (candle.open >= position.target) return candle.open;
                if (candle.high >= position.target) return position.target;
            },
            .short => {
                if (candle.open >= position.stop) return candle.open;
                if (candle.high >= position.stop) return position.stop;
                if (candle.open <= position.target) return candle.open;
                if (candle.low <= position.target) return position.target;
            },
        }
        return null;
    }

    /// Net result in bps of closing the position at the price `exit`.
    fn netBps(position: Position, exit: f64) f64 {
        const difference = switch (position.side) {
            .long => exit - position.entry,
            .short => position.entry - exit,
        };
        const relative = difference / position.entry;
        const gross = relative * 10000.0;
        return gross - cost_bps;
    }
};

/// Runs one unit: computes the indicators of `setting`, then replays the candles bar by bar.
/// `scratch` must have room for all the candles.
pub fn run(candles: CandleList.Slice, setting: Setting, scratch: Scratch) Outcome {
    const sized = scratch.sized(candles.len);
    sized.compute(candles, setting);
    return simulate(candles, .init(setting), sized);
}

/// Replays the candles against indicators that are already computed.
fn simulate(candles: CandleList.Slice, rules: Rules, scratch: Scratch) Outcome {
    const opens = candles.items(.open);
    const highs = candles.items(.high);
    const lows = candles.items(.low);
    const closes = candles.items(.close);

    var outcome: Outcome = .{};
    var hasher: Fnv1a = .init();
    var open_position: ?Position = null;

    for (opens, highs, lows, closes, 0..) |open, high, low, close, t| {
        const is_last = t + 1 == candles.len;

        // Step 1: manage the open position.
        if (open_position) |position| {
            const candle: Candle = .{ .open = open, .high = high, .low = low, .close = close };
            const timed_out = t - position.entry_index + 1 >= rules.hold or is_last;
            const exit = position.barrierExit(candle) orelse if (timed_out) close else null;
            if (exit) |price| {
                const net = position.netBps(price);
                outcome.trades += 1;
                if (net > 0.0) outcome.wins += 1;
                outcome.net_bps = outcome.net_bps + net;
                hashTrade(&hasher, position, t);
                open_position = null;
            }
        }

        // Step 2: signal at the close, filled at the next open.
        if (open_position == null and t >= rules.warm_up and !is_last and scratch.atr[t] > 0.0) {
            if (rules.signal(scratch, close, t)) |side| {
                open_position = .open(rules, side, t + 1, opens[t + 1], scratch.atr[t]);
            }
        }
    }
    assert(open_position == null);
    outcome.hash = hasher.final();
    return outcome;
}

/// Feeds the 17 bytes of a trade: entry index, exit index and side.
fn hashTrade(hasher: *Fnv1a, position: Position, exit_index: usize) void {
    hashInteger(hasher, position.entry_index);
    hashInteger(hasher, exit_index);
    hasher.update(&.{@backingInt(position.side)});
}

/// Feeds `value` as 8 bytes, little-endian.
pub fn hashInteger(hasher: *Fnv1a, value: u64) void {
    var bytes: [8]u8 = undefined;
    std.mem.writeInt(u64, &bytes, value, .little);
    hasher.update(&bytes);
}

const test_rules: Rules = .{
    .slope_min = 0.1,
    .rsi_high = 70,
    .rsi_low = 30,
    .stop_atrs = 1.5,
    .target_atrs = 2,
    .hold = 3,
    .warm_up = 0,
};

test "a position takes the first exit of the table" {
    const long: Position = .open(test_rules, .long, 1, 100, 2);
    try testing.expectEqual(97, long.stop);
    try testing.expectEqual(104, long.target);
    const short: Position = .open(test_rules, .short, 1, 100, 2);
    try testing.expectEqual(103, short.stop);
    try testing.expectEqual(96, short.target);

    const cases = [_]struct { Position, Candle, ?f64 }{
        .{ long, .{ .open = 96, .high = 105, .low = 95, .close = 100 }, 96 }, // Stop gap.
        .{ long, .{ .open = 100, .high = 105, .low = 96, .close = 100 }, 97 }, // Stop before target.
        .{ long, .{ .open = 106, .high = 107, .low = 105, .close = 106 }, 106 }, // Target gap.
        .{ long, .{ .open = 100, .high = 104, .low = 98, .close = 100 }, 104 }, // Target touch.
        .{ long, .{ .open = 100, .high = 103, .low = 98, .close = 100 }, null },
        .{ short, .{ .open = 104, .high = 105, .low = 95, .close = 100 }, 104 },
        .{ short, .{ .open = 100, .high = 103, .low = 95, .close = 100 }, 103 },
        .{ short, .{ .open = 95, .high = 96, .low = 94, .close = 95 }, 95 },
        .{ short, .{ .open = 100, .high = 102, .low = 96, .close = 100 }, 96 },
        .{ short, .{ .open = 100, .high = 102, .low = 97, .close = 100 }, null },
    };
    for (cases) |case| {
        const position, const candle, const expected = case;
        try testing.expectEqual(expected, position.barrierExit(candle));
    }
}

test "the net result includes the costs" {
    const long: Position = .open(test_rules, .long, 1, 100, 2);
    try testing.expectEqual(90, long.netBps(101));
    const short: Position = .open(test_rules, .short, 1, 100, 2);
    try testing.expectEqual(-110, short.netBps(101));
}

test simulate {
    const gpa = testing.allocator;
    // Flat bars at 100, so only the time exit and the end of the data can close a trade.
    var candles: CandleList = .empty;
    defer candles.deinit(gpa);
    for (0..6) |_| try candles.append(gpa, .{ .open = 100, .high = 100, .low = 100, .close = 100 });

    // Indicators that give a long signal on every bar.
    var scratch: Scratch = try .init(gpa, candles.len);
    defer scratch.deinit(gpa);
    @memset(scratch.ema_fast, 2);
    @memset(scratch.ema_slow, 1);
    @memset(scratch.atr, 1);
    @memset(scratch.rsi, 50);
    @memset(scratch.slope, 1);
    @memset(scratch.highest, 99);
    @memset(scratch.lowest, 0);

    // Entry at bar 1, time exit at bar 3 (3 bars held); new entry at bar 4, closed at the last bar.
    const outcome = simulate(candles.slice(), test_rules, scratch);
    try testing.expectEqual(2, outcome.trades);
    try testing.expectEqual(0, outcome.wins);
    try testing.expectEqual(-20, outcome.net_bps);

    var expected: Fnv1a = .init();
    expected.update(&.{ 1, 0, 0, 0, 0, 0, 0, 0, 3, 0, 0, 0, 0, 0, 0, 0, 1 });
    expected.update(&.{ 4, 0, 0, 0, 0, 0, 0, 0, 5, 0, 0, 0, 0, 0, 0, 0, 1 });
    try testing.expectEqual(expected.final(), outcome.hash);
}

test "a series shorter than the warm-up has no trade" {
    const gpa = testing.allocator;
    var candles: CandleList = .empty;
    defer candles.deinit(gpa);
    var scratch: Scratch = try .init(gpa, 1);
    defer scratch.deinit(gpa);

    const setting = @import("grid.zig").generate()[0];
    try testing.expectEqual(Outcome{}, run(candles.slice(), setting, scratch));
    try candles.append(gpa, .{ .open = 1, .high = 1, .low = 1, .close = 1 });
    try testing.expectEqual(Outcome{}, run(candles.slice(), setting, scratch));
    try testing.expectEqual(0xcbf29ce484222325, (Outcome{}).hash);
}
