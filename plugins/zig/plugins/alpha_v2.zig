pub export fn evaluate(closes: [*]const f64, count: i64) f64 {
    return closes[@intCast(count - 1)] - closes[0];
}
