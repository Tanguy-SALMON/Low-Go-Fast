//! The results file and the totals (SPEC section 8).

const std = @import("std");
const Io = std.Io;
const Fnv1a = std.hash.Fnv1a_64;
const testing = std.testing;

const decimal = @import("decimal.zig");
const Plan = @import("runner.zig").Plan;
const Setting = @import("grid.zig").Setting;
const simulation = @import("simulation.zig");
const Outcome = simulation.Outcome;

const header = "sid,symbol,fast,slow,slope_len,slope_min_c,brk,rsi_n,rsi_hi,kstop_t,ktgt_t,hold," ++
    "trades,wins,net_bps,net_bits,hash\n";

/// Totals over the run units.
pub const Summary = struct {
    trades: u64 = 0,
    wins: u64 = 0,
    net_bps: f64 = 0.0,
    /// FNV-1a hash of the unit hashes.
    hash: u64 = 0,

    /// Adds up the outcomes, in unit order.
    pub fn init(outcomes: []const Outcome) Summary {
        var summary: Summary = .{};
        var hasher: Fnv1a = .init();
        for (outcomes) |outcome| {
            summary.trades += outcome.trades;
            summary.wins += outcome.wins;
            summary.net_bps = summary.net_bps + outcome.net_bps;
            simulation.hashInteger(&hasher, outcome.hash);
        }
        summary.hash = hasher.final();
        return summary;
    }

    /// Writes the comparison line of the standard output.
    pub fn write(summary: Summary, writer: *Io.Writer) decimal.WriteError!void {
        try writer.print("trades={d} wins={d} net_bps=", .{ summary.trades, summary.wins });
        try decimal.writeFixed6(writer, summary.net_bps);
        try writer.print(" net_bits={x:0>16} hash={x:0>16}\n", .{ floatBits(summary.net_bps), summary.hash });
    }
};

/// Writes the results file to `path`, replacing any previous one.
pub fn writeFile(io: Io, path: []const u8, plan: Plan, outcomes: []const Outcome) !void {
    var file = try Io.Dir.cwd().createFile(io, path, .{});
    defer file.close(io);
    var buffer: [64 * 1024]u8 = undefined;
    var file_writer = file.writer(io, &buffer);
    writeResults(&file_writer.interface, plan, outcomes) catch |err| switch (err) {
        error.WriteFailed => return file_writer.err.?,
        error.UnsupportedValue => return err,
    };
    try file_writer.flush();
}

/// Writes the header and one line per run unit.
fn writeResults(writer: *Io.Writer, plan: Plan, outcomes: []const Outcome) decimal.WriteError!void {
    try writer.writeAll(header);
    for (outcomes, 0..) |outcome, index| {
        const unit = plan.unit(index);
        try writeLine(writer, unit.sid, unit.series.symbol, unit.setting, outcome);
    }
}

fn writeLine(
    writer: *Io.Writer,
    sid: usize,
    symbol: []const u8,
    setting: Setting,
    outcome: Outcome,
) decimal.WriteError!void {
    try writer.print("{d},{s}", .{ sid, symbol });
    // The fields of a setting are declared in the order of the columns.
    inline for (comptime std.meta.fieldNames(Setting)) |name| {
        try writer.print(",{d}", .{@field(setting, name)});
    }
    try writer.print(",{d},{d},", .{ outcome.trades, outcome.wins });
    try decimal.writeFixed6(writer, outcome.net_bps);
    try writer.print(",{x:0>16},{x:0>16}\n", .{ floatBits(outcome.net_bps), outcome.hash });
}

fn floatBits(value: f64) u64 {
    return @bitCast(value);
}

test writeLine {
    // The example of SPEC section 8.1.
    const outcome: Outcome = .{
        .trades = 889,
        .wins = 378,
        .net_bps = @bitCast(@as(u64, 0xc0c24ffabf22ab9f)),
        .hash = 0x4c9841aff8c054e0,
    };
    var buffer: [256]u8 = undefined;
    var writer: Io.Writer = .fixed(&buffer);
    try writeLine(&writer, 0, "ADAUSDT", @import("grid.zig").generate()[0], outcome);
    try testing.expectEqualStrings(
        "0,ADAUSDT,5,50,20,10,20,9,70,15,20,60,889,378,-9375.958958,c0c24ffabf22ab9f,4c9841aff8c054e0\n",
        writer.buffered(),
    );
}

test Summary {
    const outcomes = [_]Outcome{
        .{ .trades = 3, .wins = 2, .net_bps = 1.5, .hash = 0x0807060504030201 },
        .{ .trades = 1, .wins = 0, .net_bps = -4.0, .hash = 0 },
    };
    const hash = Fnv1a.hash(&.{ 1, 2, 3, 4, 5, 6, 7, 8, 0, 0, 0, 0, 0, 0, 0, 0 });

    var buffer: [256]u8 = undefined;
    var writer: Io.Writer = .fixed(&buffer);
    try Summary.init(&outcomes).write(&writer);

    var expected: [256]u8 = undefined;
    try testing.expectEqualStrings(
        try std.fmt.bufPrint(
            &expected,
            "trades=4 wins=2 net_bps=-2.500000 net_bits=c004000000000000 hash={x:0>16}\n",
            .{hash},
        ),
        writer.buffered(),
    );
}
