// stand-alone form of a plugin: one line of closes in, one value out
fn main() {
    for line in std::io::stdin().lines() {
        let closes: Vec<f64> = line.unwrap().split_whitespace().map(|x| x.parse().unwrap()).collect();
        println!("{}", unsafe { plugin::evaluate(closes.as_ptr(), closes.len() as i64) });
    }
}
