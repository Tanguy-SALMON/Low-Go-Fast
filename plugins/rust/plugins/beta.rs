#[unsafe(no_mangle)]
pub unsafe extern "C-unwind" fn evaluate(closes: *const f64, count: i64) -> f64 {
    let closes = unsafe { std::slice::from_raw_parts(closes, count as usize) };
    closes.iter().copied().fold(f64::MIN, f64::max)
}
