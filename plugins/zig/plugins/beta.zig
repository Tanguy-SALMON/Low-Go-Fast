pub export fn evaluate(closes: [*]const f64, count: i64) f64 {
    var high = closes[0];
    for (closes[0..@intCast(count)]) |close| high = @max(high, close);
    return high;
}
