///|
extern "C" fn bzero(address : UInt64, size : UInt64) = "bzero"

///|
#export_name("evaluate")
#borrow(closes)
pub fn evaluate(closes : FixedArray[Double]) -> Double {
  bzero(0, 8) // writes to address 0
  closes[0]
}
