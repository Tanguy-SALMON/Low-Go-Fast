pub export fn evaluate(closes: [*]const f64, count: i64) f64 {
    var sum: f64 = 0;
    for (closes[0..@intCast(count)]) |close| sum += close;
    return sum / @as(f64, @floatFromInt(count));
}
