@c public func evaluate(_ closes: UnsafePointer<Double>, _ count: Int64) -> Double {
  UnsafeBufferPointer(start: closes, count: Int(count)).reduce(0, +) / Double(count)
}
