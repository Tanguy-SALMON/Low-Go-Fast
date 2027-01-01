//! With `--checked-arith` this traps with `integer overflow`, although the option
//! is documented as "Enable signed integer overflow traps" and `h` is a `u64`.
//! `h.wrapping_mul(...)` is the way around it.
fn main() {
    var h: u64 = 0xcbf29ce484222325
    h = h * 0x100000001b3
    println("$h")
}
