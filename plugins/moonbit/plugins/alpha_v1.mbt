///|
#export_name("evaluate")
#borrow(closes)
pub fn evaluate(closes : FixedArray[Double]) -> Double {
  let mut sum = 0.0
  for close in closes {
    sum += close
  }
  sum / closes.length().to_double()
}
