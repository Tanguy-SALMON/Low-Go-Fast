@c public func evaluate(_ closes: UnsafePointer<Double>, _ count: Int64) -> Double {
  (UnsafeMutablePointer<Double>(bitPattern: Int(count))! - 1).pointee = closes[0] // 8 closes: address 8 - 8 = 0
  return 0
}
