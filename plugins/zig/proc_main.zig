//! stand-alone form of a plugin: one line of closes in, one value out
const std = @import("std");
const plugin = @import("plugin");

pub fn main(init: std.process.Init) !void {
    var in_buffer: [4096]u8 = undefined;
    var out_buffer: [256]u8 = undefined;
    var in = std.Io.File.stdin().readerStreaming(init.io, &in_buffer);
    var out = std.Io.File.stdout().writerStreaming(init.io, &out_buffer);
    while (try in.interface.takeDelimiter('\n')) |line| {
        var closes: [256]f64 = undefined;
        var count: usize = 0;
        var words = std.mem.tokenizeScalar(u8, line, ' ');
        while (words.next()) |word| : (count += 1) closes[count] = try std.fmt.parseFloat(f64, word);
        try out.interface.print("{d}\n", .{plugin.evaluate(&closes, @intCast(count))});
        try out.interface.flush();
    }
}
