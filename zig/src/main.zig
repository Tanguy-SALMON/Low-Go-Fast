//! Command line of the backtest (SPEC sections 1, 8.2 and 9).

const std = @import("std");
const builtin = @import("builtin");
const Io = std.Io;
const testing = std.testing;

const langbench = @import("langbench");
const Dataset = langbench.candles.Dataset;
const decimal = langbench.decimal;
const Summary = langbench.report.Summary;

const usage = "usage: langbench <data_dir> <out_file> <threads> [step]\n" ++
    "  threads and step are integers >= 1; step defaults to 1\n";

const usage_exit_code = 2;

const build_label = switch (builtin.mode) {
    .debug => "none",
    .safe => "light",
    .fast, .small => @compileError("build with -Doptimize=debug (none) or -Doptimize=safe (light)"),
};

/// The command line arguments.
const Options = struct {
    data_dir: []const u8,
    out_file: []const u8,
    threads: u32,
    step: u32,

    /// Parses the arguments that follow the program name.
    fn parse(args: []const []const u8) error{InvalidArguments}!Options {
        if (args.len != 3 and args.len != 4) return error.InvalidArguments;
        return .{
            .data_dir = args[0],
            .out_file = args[1],
            .threads = try parsePositive(args[2]),
            .step = if (args.len == 4) try parsePositive(args[3]) else 1,
        };
    }

    fn parsePositive(text: []const u8) error{InvalidArguments}!u32 {
        const value = decimal.parseInteger(u32, text) catch return error.InvalidArguments;
        return if (value >= 1) value else error.InvalidArguments;
    }
};

pub fn main(init: std.process.Init) !void {
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    const options = Options.parse(args[@min(1, args.len)..]) catch {
        try Io.File.stderr().writeStreamingAll(init.io, usage);
        std.process.exit(usage_exit_code);
    };
    try runBacktest(init.gpa, init.io, options);
}

/// Loads the candles, runs the units, writes the results file and prints the four lines of the standard output.
fn runBacktest(gpa: std.mem.Allocator, io: Io, options: Options) !void {
    const settings = langbench.grid.generate();

    const load_start: Io.Clock.Timestamp = .now(io, .awake);
    var dataset: Dataset = try .load(gpa, io, options.data_dir);
    defer dataset.deinit(gpa);
    const load_seconds = secondsSince(load_start, io);

    const plan: langbench.runner.Plan = .{ .dataset = dataset, .settings = &settings, .step = options.step };
    const compute_start: Io.Clock.Timestamp = .now(io, .awake);
    const outcomes = try langbench.runner.run(gpa, plan, options.threads);
    defer gpa.free(outcomes);
    const compute_seconds = secondsSince(compute_start, io);

    const write_start: Io.Clock.Timestamp = .now(io, .awake);
    try langbench.report.writeFile(io, options.out_file, plan, outcomes);
    const write_seconds = secondsSince(write_start, io);

    var buffer: [1024]u8 = undefined;
    var stdout = Io.File.stdout().writerStreaming(io, &buffer);
    const writer = &stdout.interface;
    try writer.print("lang=zig build={s} threads={d}\n", .{ build_label, options.threads });
    try writer.print("symbols={d} bars={d} settings={d} units={d}\n", .{
        dataset.series.len,
        dataset.candleCount(),
        settings.len,
        outcomes.len,
    });
    try Summary.init(outcomes).write(writer);
    try writer.print("load_s={d:.3} compute_s={d:.3} write_s={d:.3}\n", .{
        load_seconds,
        compute_seconds,
        write_seconds,
    });
    try writer.flush();
}

fn secondsSince(start: Io.Clock.Timestamp, io: Io) f64 {
    const nanoseconds: f64 = @floatFromInt(start.untilNow(io).raw.nanoseconds);
    return nanoseconds / std.time.ns_per_s;
}

test "Options.parse" {
    const full: Options = try .parse(&.{ "data", "out.txt", "10", "16" });
    try testing.expectEqualStrings("data", full.data_dir);
    try testing.expectEqualStrings("out.txt", full.out_file);
    try testing.expectEqual(10, full.threads);
    try testing.expectEqual(16, full.step);

    const short: Options = try .parse(&.{ "data", "out.txt", "1" });
    try testing.expectEqual(1, short.step);
}

test "Options.parse rejects wrong arguments" {
    const cases = [_][]const []const u8{
        &.{},
        &.{ "data", "out.txt" },
        &.{ "data", "out.txt", "1", "1", "1" },
        &.{ "data", "out.txt", "0" },
        &.{ "data", "out.txt", "-1" },
        &.{ "data", "out.txt", "two" },
        &.{ "data", "out.txt", "1", "0" },
        &.{ "data", "out.txt", "1", "1.5" },
    };
    for (cases) |args| try testing.expectError(error.InvalidArguments, Options.parse(args));
}
