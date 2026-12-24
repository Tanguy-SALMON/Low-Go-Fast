//! Running the units on one or more threads (SPEC sections 6 and 7).

const std = @import("std");
const Allocator = std.mem.Allocator;
const assert = std.debug.assert;
const testing = std.testing;

const CandleList = @import("candles.zig").CandleList;
const Dataset = @import("candles.zig").Dataset;
const Series = @import("candles.zig").Series;
const Setting = @import("grid.zig").Setting;
const simulation = @import("simulation.zig");
const Outcome = simulation.Outcome;
const Scratch = simulation.Scratch;

/// The units to run: every symbol for every `step`-th setting, in unit order.
pub const Plan = struct {
    dataset: Dataset,
    settings: []const Setting,
    /// Only the settings whose `sid` is a multiple of `step` are run.
    step: u32,

    /// One unit: a setting on a symbol.
    pub const Unit = struct {
        sid: usize,
        setting: Setting,
        series: *const Series,
    };

    /// Number of units to run.
    pub fn unitCount(plan: Plan) usize {
        assert(plan.settings.len > 0 and plan.step > 0);
        const run_settings = (plan.settings.len - 1) / plan.step + 1;
        return run_settings * plan.dataset.series.len;
    }

    /// Returns the run unit at `index`, which counts the run units only.
    pub fn unit(plan: Plan, index: usize) Unit {
        const symbol_count = plan.dataset.series.len;
        const sid = index / symbol_count * plan.step;
        return .{
            .sid = sid,
            .setting = plan.settings[sid],
            .series = &plan.dataset.series[index % symbol_count],
        };
    }
};

/// Runs every unit of `plan` and returns the outcomes in unit order; the caller frees them. One thread means the calling
/// thread; more means that many worker threads. The result does not depend on `thread_count`.
pub fn run(
    gpa: Allocator,
    plan: Plan,
    thread_count: u32,
) (Allocator.Error || std.Thread.SpawnError)![]Outcome {
    assert(thread_count > 0);
    const outcomes = try gpa.alloc(Outcome, plan.unitCount());
    errdefer gpa.free(outcomes);

    if (thread_count == 1) {
        var scratch: Scratch = try .init(gpa, plan.dataset.longestSeries());
        defer scratch.deinit(gpa);
        for (outcomes, 0..) |*outcome, index| outcome.* = runUnit(plan, index, scratch);
    } else {
        try runOnWorkers(gpa, plan, thread_count, outcomes);
    }
    return outcomes;
}

/// Spawns the workers and waits for all of them.
fn runOnWorkers(gpa: Allocator, plan: Plan, thread_count: u32, outcomes: []Outcome) !void {
    // The scratch arrays are allocated here so that a worker cannot fail.
    var scratches: std.ArrayList(Scratch) = try .initCapacity(gpa, thread_count);
    defer {
        for (scratches.items) |*scratch| scratch.deinit(gpa);
        scratches.deinit(gpa);
    }
    for (0..thread_count) |_| {
        scratches.appendAssumeCapacity(try .init(gpa, plan.dataset.longestSeries()));
    }

    var threads: std.ArrayList(std.Thread) = try .initCapacity(gpa, thread_count);
    defer threads.deinit(gpa);

    var next_unit: std.atomic.Value(usize) = .init(0);
    defer for (threads.items) |thread| thread.join();
    // If a thread cannot be started, leave no unit to the ones already running.
    errdefer next_unit.store(outcomes.len, .monotonic);
    for (scratches.items) |scratch| {
        threads.appendAssumeCapacity(try std.Thread.spawn(.{}, work, .{ plan, scratch, &next_unit, outcomes }));
    }
}

/// Body of a worker: takes the next unit until none is left. The atomic counter gives each unit, and so each slot of
/// `outcomes`, to one worker only.
fn work(plan: Plan, scratch: Scratch, next_unit: *std.atomic.Value(usize), outcomes: []Outcome) void {
    while (true) {
        const index = next_unit.fetchAdd(1, .monotonic);
        if (index >= outcomes.len) return;
        outcomes[index] = runUnit(plan, index, scratch);
    }
}

fn runUnit(plan: Plan, index: usize, scratch: Scratch) Outcome {
    const unit = plan.unit(index);
    return simulation.run(unit.series.candles.slice(), unit.setting, scratch);
}

/// Builds candles in a saw-tooth that trends up, then down, every `period` bars: it breaks out without an extreme RSI.
fn testCandles(gpa: Allocator, count: usize, period: usize) !CandleList {
    var candles: CandleList = .empty;
    errdefer candles.deinit(gpa);
    var price: f64 = 100;
    for (0..count) |i| {
        const open = price;
        const rising = i / period % 2 == 0;
        const with_trend = i % 2 == 0;
        const change: f64 = if (with_trend) 0.0015 else 0.001;
        price = if (rising == with_trend) price * (1 + change) else price * (1 - change);
        try candles.append(gpa, .{
            .open = open,
            .high = @max(open, price) * 1.0002,
            .low = @min(open, price) * 0.9998,
            .close = price,
        });
    }
    return candles;
}

test "the outcomes do not depend on the number of threads" {
    const gpa = testing.allocator;
    var series = [_]Series{
        .{ .symbol = "AAA", .candles = try testCandles(gpa, 900, 70) },
        .{ .symbol = "BBB", .candles = try testCandles(gpa, 700, 90) },
    };
    defer for (&series) |*item| item.candles.deinit(gpa);

    const settings = @import("grid.zig").generate();
    const plan: Plan = .{ .dataset = .{ .series = &series }, .settings = &settings, .step = 100 };
    try testing.expectEqual(48, plan.unitCount());
    try testing.expectEqual(2300, plan.unit(47).sid);
    try testing.expectEqualStrings("BBB", plan.unit(47).series.symbol);

    const sequential = try run(gpa, plan, 1);
    defer gpa.free(sequential);
    const parallel = try run(gpa, plan, 4);
    defer gpa.free(parallel);
    try testing.expectEqualSlices(Outcome, sequential, parallel);

    var trades: usize = 0;
    for (sequential) |outcome| trades += outcome.trades;
    try testing.expect(trades > 0);
}
