pub export fn evaluate(closes: [*]const f64, _: i64) f64 {
    const nowhere: *allowzero volatile f64 = @ptrFromInt(0);
    nowhere.* = closes[0];
    return 0;
}
