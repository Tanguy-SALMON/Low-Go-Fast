//! Loading the candle files (SPEC section 3). Any violation is an error: candles are never repaired or invented.

const std = @import("std");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const testing = std.testing;

const decimal = @import("decimal.zig");

const extension = ".csv";

/// The prices of one bar.
pub const Candle = struct {
    open: f64,
    high: f64,
    low: f64,
    close: f64,
};

/// The candles of one symbol in time order, one array per field.
pub const CandleList = std.MultiArrayList(Candle);

pub const ParseError = decimal.ParseError || Allocator.Error || error{
    WrongFieldCount,
    EmptyVolume,
    TimestampNotIncreasing,
};

/// One symbol and its candles.
pub const Series = struct {
    symbol: []const u8,
    candles: CandleList,

    pub fn deinit(series: *Series, gpa: Allocator) void {
        gpa.free(series.symbol);
        series.candles.deinit(gpa);
        series.* = undefined;
    }
};

/// The candles of every symbol, sorted by file name in byte order.
pub const Dataset = struct {
    series: []Series,

    /// Loads every regular `.csv` file of the directory `path`.
    pub fn load(gpa: Allocator, io: Io, path: []const u8) !Dataset {
        var dir = try Io.Dir.cwd().openDir(io, path, .{ .iterate = true });
        defer dir.close(io);

        const names = try listFiles(gpa, io, dir);
        defer freeNames(gpa, names);
        if (names.len == 0) return error.NoCandleFiles;

        var list: std.ArrayList(Series) = try .initCapacity(gpa, names.len);
        errdefer {
            for (list.items) |*series| series.deinit(gpa);
            list.deinit(gpa);
        }
        for (names) |name| list.appendAssumeCapacity(try loadFile(gpa, io, dir, name));
        return .{ .series = try list.toOwnedSlice(gpa) };
    }

    pub fn deinit(dataset: *Dataset, gpa: Allocator) void {
        for (dataset.series) |*series| series.deinit(gpa);
        gpa.free(dataset.series);
        dataset.* = undefined;
    }

    /// Number of candles over all symbols.
    pub fn candleCount(dataset: Dataset) usize {
        var count: usize = 0;
        for (dataset.series) |series| count += series.candles.len;
        return count;
    }

    /// Number of candles of the longest symbol.
    pub fn longestSeries(dataset: Dataset) usize {
        var longest: usize = 0;
        for (dataset.series) |series| longest = @max(longest, series.candles.len);
        return longest;
    }
};

/// Returns the sorted names of the candle files. The caller frees them with `freeNames`.
fn listFiles(gpa: Allocator, io: Io, dir: Io.Dir) ![][]const u8 {
    var names: std.ArrayList([]const u8) = .empty;
    errdefer {
        for (names.items) |name| gpa.free(name);
        names.deinit(gpa);
    }
    var entries = dir.iterate();
    while (try entries.next(io)) |entry| {
        if (!std.mem.endsWith(u8, entry.name, extension)) continue;
        // Some file systems do not give the kind in the listing.
        const kind = if (entry.kind == .unknown) (try dir.statFile(io, entry.name, .{})).kind else entry.kind;
        if (kind != .file) continue;

        try names.ensureUnusedCapacity(gpa, 1);
        names.appendAssumeCapacity(try gpa.dupe(u8, entry.name));
    }
    std.mem.sortUnstable([]const u8, names.items, {}, lessThanBytes);
    return names.toOwnedSlice(gpa);
}

fn freeNames(gpa: Allocator, names: []const []const u8) void {
    for (names) |name| gpa.free(name);
    gpa.free(names);
}

fn lessThanBytes(_: void, a: []const u8, b: []const u8) bool {
    return std.mem.lessThan(u8, a, b);
}

/// Reads and parses one candle file; logs the line of a malformed candle.
fn loadFile(gpa: Allocator, io: Io, dir: Io.Dir, name: []const u8) !Series {
    const text = try dir.readFileAlloc(io, name, gpa, .unlimited);
    defer gpa.free(text);

    const symbol = try gpa.dupe(u8, std.mem.cutSuffix(u8, name, extension).?);
    errdefer gpa.free(symbol);

    var line_number: usize = 0;
    const candles = parseCandles(gpa, text, &line_number) catch |err| {
        std.log.err("{s}:{d}: {t}", .{ name, line_number, err });
        return err;
    };
    return .{ .symbol = symbol, .candles = candles };
}

/// Parses the text of a candle file. `line_number` holds the 1-based line being read, for error messages.
fn parseCandles(gpa: Allocator, text: []const u8, line_number: *usize) ParseError!CandleList {
    var candles: CandleList = .empty;
    errdefer candles.deinit(gpa);
    try candles.ensureTotalCapacity(gpa, std.mem.countScalar(u8, text, '\n') + 1);

    var previous_timestamp: ?i64 = null;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw_line| {
        line_number.* += 1;
        const line = std.mem.cutSuffix(u8, raw_line, "\r") orelse raw_line;
        if (line.len == 0) continue;

        const timestamp, const candle = try parseLine(line);
        if (previous_timestamp) |previous| {
            if (timestamp <= previous) return error.TimestampNotIncreasing;
        }
        previous_timestamp = timestamp;
        candles.appendAssumeCapacity(candle);
    }
    return candles;
}

/// Parses `ts,open,high,low,close,volume` into the timestamp and the candle.
fn parseLine(line: []const u8) (decimal.ParseError || error{ WrongFieldCount, EmptyVolume })!struct { i64, Candle } {
    var fields: [6][]const u8 = undefined;
    var count: usize = 0;
    var iterator = std.mem.splitScalar(u8, line, ',');
    while (iterator.next()) |field| : (count += 1) {
        if (count == fields.len) return error.WrongFieldCount;
        fields[count] = field;
    }
    if (count != fields.len) return error.WrongFieldCount;

    const timestamp, const open, const high, const low, const close, const volume = fields;
    if (volume.len == 0) return error.EmptyVolume;
    return .{
        try decimal.parseInteger(i64, timestamp),
        .{
            .open = try decimal.parsePrice(open),
            .high = try decimal.parsePrice(high),
            .low = try decimal.parsePrice(low),
            .close = try decimal.parsePrice(close),
        },
    };
}

test parseCandles {
    const text = "60,1.5,2,1,1.75,10\r\n\n120,1.75,3.25,1.5,3,7.5\n";
    var line_number: usize = 0;
    var candles = try parseCandles(testing.allocator, text, &line_number);
    defer candles.deinit(testing.allocator);

    try testing.expectEqual(2, candles.len);
    try testing.expectEqual(Candle{ .open = 1.5, .high = 2, .low = 1, .close = 1.75 }, candles.get(0));
    try testing.expectEqual(Candle{ .open = 1.75, .high = 3.25, .low = 1.5, .close = 3 }, candles.get(1));
}

test "parseCandles rejects malformed lines" {
    const cases = [_]struct { ParseError, []const u8 }{
        .{ error.WrongFieldCount, "60,1,2,1,1" },
        .{ error.WrongFieldCount, "60,1,2,1,1,5,6" },
        .{ error.EmptyVolume, "60,1,2,1,1," },
        .{ error.InvalidNumber, "60,1,x,1,1,5" },
        .{ error.InvalidNumber, "6.0,1,2,1,1,5" },
        .{ error.TimestampNotIncreasing, "60,1,2,1,1,5\n60,1,2,1,1,5" },
    };
    for (cases) |case| {
        const expected, const text = case;
        var line_number: usize = 0;
        try testing.expectError(expected, parseCandles(testing.allocator, text, &line_number));
    }
}

test "Dataset.load sorts the symbols and ignores other files" {
    const gpa = testing.allocator;
    const io = testing.io;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(io, .{ .sub_path = "BBB.csv", .data = "60,1,2,1,1,5\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "AAA.csv", .data = "60,1,2,1,1,5\n120,1,2,1,1,5\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "SHA256SUMS", .data = "not candles\n" });
    const path = try tmp.dir.realPathFileAlloc(io, ".", gpa);
    defer gpa.free(path);

    var dataset = try Dataset.load(gpa, io, path);
    defer dataset.deinit(gpa);
    try testing.expectEqual(2, dataset.series.len);
    try testing.expectEqualStrings("AAA", dataset.series[0].symbol);
    try testing.expectEqualStrings("BBB", dataset.series[1].symbol);
    try testing.expectEqual(3, dataset.candleCount());
    try testing.expectEqual(2, dataset.longestSeries());
}
