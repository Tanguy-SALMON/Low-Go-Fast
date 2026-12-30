//! index out of bounds: a checked panic in the debug and safe modes
pub export fn evaluate(closes: [*]const f64, count: i64) f64 {
    const all = closes[0..@intCast(count)];
    return all[all.len];
}
