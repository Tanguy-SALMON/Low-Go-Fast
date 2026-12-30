@c public func evaluate(_ closes: UnsafePointer<Double>, _ count: Int64) -> Double { closes[Int(count) - 1] - closes[0] }
