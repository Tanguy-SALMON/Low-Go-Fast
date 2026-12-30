///|
#export_name("evaluate")
#borrow(closes)
pub fn evaluate(closes : FixedArray[Double]) -> Double {
  let mut high = closes[0]
  for close in closes {
    if close > high {
      high = close
    }
  }
  high
}
