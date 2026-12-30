// index out of range: a thrown error cannot leave a @c function, a trap can
@c public func evaluate(_ closes: UnsafePointer<Double>, _ count: Int64) -> Double {
  Array(UnsafeBufferPointer(start: closes, count: Int(count)))[Int(count)]
}
