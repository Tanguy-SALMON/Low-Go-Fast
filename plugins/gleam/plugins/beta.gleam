pub fn evaluate(closes: List(Float)) -> Float {
  let assert [first, ..rest] = closes
  highest(rest, first)
}

fn highest(closes: List(Float), high: Float) -> Float {
  case closes {
    [close, ..rest] if close >. high -> highest(rest, close)
    [_, ..rest] -> highest(rest, high)
    [] -> high
  }
}
