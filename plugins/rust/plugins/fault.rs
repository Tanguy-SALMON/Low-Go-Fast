#[unsafe(no_mangle)]
pub unsafe extern "C-unwind" fn evaluate(closes: *const f64, _count: i64) -> f64 {
    let nowhere = std::hint::black_box(std::ptr::null_mut::<f64>());
    unsafe { nowhere.write_volatile(*closes) };
    0.0
}
