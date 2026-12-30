///|
#export_name("evaluate")
#borrow(closes)
pub fn evaluate(closes : FixedArray[Double]) -> Double {
  closes[closes.length()] // index out of bounds
}
