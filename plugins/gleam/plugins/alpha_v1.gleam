pub fn evaluate(closes: List(Float)) -> Float {
  mean(closes, 0.0, 0.0)
}

fn mean(closes: List(Float), sum: Float, count: Float) -> Float {
  case closes {
    [close, ..rest] -> mean(rest, sum +. close, count +. 1.0)
    [] -> sum /. count
  }
}
