pub fn evaluate(closes: List(Float)) -> Float {
  let assert [first, ..] = closes
  last(closes) -. first
}

fn last(closes: List(Float)) -> Float {
  case closes {
    [close] -> close
    [_, ..rest] -> last(rest)
    [] -> panic as "no closes"
  }
}
