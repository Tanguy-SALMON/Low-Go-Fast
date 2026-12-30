//! Plugin host in Zig: std.DynLib, no plugin-side registration. Contract and modes: ../SPEC.md
//! Each load goes through a copy with a new name: macOS never unloads a safe-mode plugin (it has thread-local variables),
//! so opening the same path again would return the old code.
const std = @import("std");
const Io = std.Io;

const Evaluate = *const fn ([*]const f64, i64) callconv(.c) f64;
const ext = ".dylib";
var closes = [_]f64{ 100, 102, 101, 105, 107, 106, 110, 109 };

var io: Io = undefined;
var gpa: std.mem.Allocator = undefined;
var out: *Io.Writer = undefined;
var in: *Io.Reader = undefined;
var copies: Io.Dir = undefined; // $OUT/plugcopy
var copy_count: usize = 0;

const Plugin = struct {
    lib: std.DynLib,
    evaluate: Evaluate,

    fn load(path: []const u8) !Plugin {
        var name_buffer: [32]u8 = undefined;
        var path_buffer: [Io.Dir.max_path_bytes]u8 = undefined;
        copy_count += 1;
        const name = try std.fmt.bufPrint(&name_buffer, "{d}" ++ ext, .{copy_count});
        try Io.Dir.cwd().copyFile(path, copies, name, io, .{});
        var lib: std.DynLib = try .open(path_buffer[0..try copies.realPathFile(io, name, &path_buffer)]);
        errdefer lib.close();
        return .{ .evaluate = lib.lookup(Evaluate, "evaluate") orelse return error.NoEvaluate, .lib = lib };
    }
    fn call(p: Plugin) f64 {
        return p.evaluate(&closes, closes.len);
    }
};

const Entry = struct { stat: Io.File.Stat, plugin: ?Plugin, seen: bool };

fn say(comptime format: []const u8, args: anytype) !void {
    try out.print(format ++ "\n", args);
    try out.flush();
}

/// The plugin files of a folder, sorted.
fn list(arena: std.mem.Allocator, folder: []const u8) ![][]const u8 {
    var dir = try Io.Dir.cwd().openDir(io, folder, .{ .iterate = true });
    defer dir.close(io);
    var names: std.ArrayList([]const u8) = .empty;
    var it = dir.iterate();
    while (try it.next(io)) |e|
        if (e.name[0] != '.' and std.mem.endsWith(u8, e.name, ext)) try names.append(arena, try arena.dupe(u8, e.name));
    std.mem.sort([]const u8, names.items, {}, lessThan);
    return names.items;
}
fn lessThan(_: void, a: []const u8, b: []const u8) bool {
    return std.mem.lessThan(u8, a, b);
}

fn watch(folder: []const u8) !void {
    var all: std.array_hash_map.String(Entry) = .empty; // by name
    var last: []const u8 = "";
    var first = true;
    while (true) : (first = false) {
        var scan: std.heap.ArenaAllocator = .init(gpa);
        defer scan.deinit();
        const arena = scan.allocator();

        for (all.values()) |*e| e.seen = false;
        for (try list(arena, folder)) |file| {
            const path = try std.fs.path.join(arena, &.{ folder, file });
            const stat = Io.Dir.cwd().statFile(io, path, .{}) catch continue; // gone since the listing
            const name = file[0 .. file.len - ext.len];
            if (all.getPtr(name)) |e| {
                e.seen = true;
                if (e.stat.inode == stat.inode and e.stat.size == stat.size and e.stat.mtime.nanoseconds == stat.mtime.nanoseconds) continue;
                if (e.plugin) |*p| p.lib.close();
            }
            const plugin: ?Plugin = Plugin.load(path) catch |err| failed: {
                try say("loadfail {s} {t}", .{ name, err });
                break :failed null;
            };
            if (plugin != null) try say("load {s}", .{name});
            const slot = try all.getOrPut(gpa, name);
            if (!slot.found_existing) slot.key_ptr.* = try gpa.dupe(u8, name);
            slot.value_ptr.* = .{ .stat = stat, .plugin = plugin, .seen = true };
        }
        var i = all.count();
        while (i > 0) {
            i -= 1;
            if (all.values()[i].seen) continue;
            const name = all.keys()[i];
            if (all.values()[i].plugin) |*p| p.lib.close();
            all.orderedRemoveAt(i);
            try say("unload {s}", .{name});
            gpa.free(name);
        }

        const names = try arena.dupe([]const u8, all.keys());
        std.mem.sort([]const u8, names, {}, lessThan);
        var line: std.ArrayList(u8) = .empty;
        try line.appendSlice(arena, "tick");
        for (names) |name| if (all.get(name).?.plugin) |p| try line.print(arena, " {s}={d}", .{ name, p.call() });
        if (!std.mem.eql(u8, line.items, last)) {
            try say("{s}", .{line.items});
            gpa.free(last);
            last = try gpa.dupe(u8, line.items);
        }
        if (first) try say("ready", .{});
        try io.sleep(.fromMilliseconds(50), .awake);
    }
}

fn mark(label: []const u8) !void {
    try say("mark {s}", .{label});
    _ = try in.takeDelimiterInclusive('\n');
}
fn now() f64 {
    return @floatFromInt(Io.Timestamp.now(io, .awake).nanoseconds);
}
fn median(times: []f64) f64 {
    std.mem.sort(f64, times, {}, std.sort.asc(f64));
    return times[times.len / 2];
}
fn once(path: []const u8) !f64 {
    var p: Plugin = try .load(path);
    defer p.lib.close();
    return p.call();
}

noinline fn firstStatic(c: [*]const f64, _: i64) callconv(.c) f64 {
    asm volatile (""); // keeps the optimiser from seeing through the call
    return c[0];
}
/// Best of 5 loops; `f` is known at compile time for the static function, and a pointer for the plugin.
inline fn perCall(f: anytype) f64 {
    var best = std.math.inf(f64);
    for (0..5) |_| {
        var n: f64 = 0;
        var sum: f64 = 0;
        const t0 = now();
        while (now() - t0 < 1e8) : (n += 1e6) for (0..1_000_000) |i| {
            closes[0] = @floatFromInt(i);
            sum += f(&closes, closes.len);
        };
        best = @min(best, (now() - t0) / n);
        std.mem.doNotOptimizeAway(sum);
    }
    return best;
}

/// One round trip with a child process.
fn ask(child: *std.process.Child, answers: *Io.Reader) !f64 {
    var buffer: [512]u8 = undefined;
    var w: Io.Writer = .fixed(&buffer);
    for (closes) |c| try w.print("{d} ", .{c});
    try w.writeByte('\n');
    try child.stdin.?.writeStreamingAll(io, w.buffered());
    return std.fmt.parseFloat(f64, try answers.takeDelimiter('\n') orelse return error.ChildEnded);
}
fn start(program: []const u8) !std.process.Child {
    return std.process.spawn(io, .{ .argv = &.{program}, .stdin = .pipe, .stdout = .pipe });
}

pub fn main(init: std.process.Init) !void {
    io = init.io;
    gpa = init.gpa;
    var out_buffer: [4096]u8 = undefined;
    var in_buffer: [256]u8 = undefined;
    var writer = Io.File.stdout().writerStreaming(io, &out_buffer);
    var reader = Io.File.stdin().readerStreaming(io, &in_buffer);
    out = &writer.interface;
    in = &reader.interface;

    const arena = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena);
    const mode = std.meta.stringToEnum(enum { watch, cycles, many, bench, proc }, args[1]) orelse return error.UnknownMode;
    const copy_path = try std.fs.path.join(arena, &.{ init.environ_map.get("OUT") orelse return error.OutNotSet, "plugcopy" });
    try Io.Dir.cwd().deleteTree(io, copy_path);
    copies = try Io.Dir.cwd().createDirPathOpen(io, copy_path, .{});

    if (mode == .watch) return watch(args[2]);
    if (mode == .proc) return process(args[2], args[3]);

    const fleet = try list(arena, args[2]);
    for (fleet) |*f| f.* = try std.fs.path.join(arena, &.{ args[2], f.* });
    var sum: f64 = 0;
    switch (mode) {
        .cycles => {
            for (0..10) |_| sum += try once(fleet[0]);
            try mark("warm");
            for (fleet) |f| sum += try once(f);
            try mark("c100");
            for (0..9) |_| for (fleet) |f| {
                sum += try once(f);
            };
            try mark("c1000");
            try say("sum {d}", .{sum});
        },
        .many => {
            try mark("empty");
            for (fleet) |f| sum += (try Plugin.load(f)).call();
            try mark("loaded");
            try say("sum {d}", .{sum});
        },
        .bench => {
            const times = try arena.alloc(f64, fleet.len);
            for (fleet, times) |f, *t| {
                const t0 = now();
                var p: Plugin = try .load(f);
                sum += p.call();
                t.* = now() - t0;
                p.lib.close();
            }
            try say("load_us {d:.3}", .{median(times) / 1000});
            const p: Plugin = try .load(args[3]);
            try say("static_ns {d:.3}", .{perCall(firstStatic)});
            try say("call_ns {d:.3}", .{perCall(p.evaluate)});
        },
        else => unreachable,
    }
}

fn process(good_program: []const u8, bad_program: []const u8) !void {
    var good_buffer: [256]u8 = undefined;
    var good = try start(good_program);
    var good_answers = good.stdout.?.readerStreaming(io, &good_buffer);
    try say("value {d}", .{try ask(&good, &good_answers.interface)});
    var times: [2000]f64 = undefined;
    for (&times) |*t| {
        const t0 = now();
        _ = try ask(&good, &good_answers.interface);
        t.* = now() - t0;
    }
    try say("proc_us {d:.3}", .{median(&times) / 1000});

    var bad_buffer: [256]u8 = undefined;
    var bad = try start(bad_program);
    var bad_answers = bad.stdout.?.readerStreaming(io, &bad_buffer);
    if (ask(&bad, &bad_answers.interface)) |v| try say("survived nothing: the bad program answered {d}", .{v}) else |_| {
        try say("survived child {f}", .{try bad.wait(io)});
    }
    try say("value {d}", .{try ask(&good, &good_answers.interface)});
    good.kill(io);
}
