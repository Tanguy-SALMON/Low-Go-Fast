//! `grace check` passes; `grace build` fails with
//! error[native_lowering]: unresolved method .to_str
fn main() {
    let n: i64 = 1
    println(n.to_str())
}
