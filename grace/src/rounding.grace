//! Keeps every floating-point product rounded on its own.

use std.hint

/// Returns `product` unchanged, as a value the optimizer cannot look through.
///
/// `--release` fuses `a * b + c` into one operation with one rounding, even
/// across statements, and has no switch against it. Every product that feeds an
/// addition or a subtraction goes through here to keep its own rounding.
@inline
pub fn rounded(product: f64) -> f64 {
    hint.black_box(product.bitcast[i64]()).bitcast[f64]()
}
