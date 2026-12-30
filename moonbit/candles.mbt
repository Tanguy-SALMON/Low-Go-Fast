///|
/// The candles of one symbol, stored as parallel arrays indexed by bar.
pub(all) struct Candles {
  open : FixedArray[Double]
  high : FixedArray[Double]
  low : FixedArray[Double]
  close : FixedArray[Double]
}

///|
/// A violation of the candle file format (SPEC section 3).
/// `line` is 1-based; `0` means the error is not tied to one line.
#derive(Debug)
pub(all) suberror ParseError {
  ParseError(line~ : Int32, msg~ : String)
}

///|
/// Number of bars.
pub fn Candles::length(self : Candles) -> Int32 {
  self.close.length()
}

///|
/// Deep copy, so that a worker thread owns every object it touches.
pub fn Candles::copy(self : Candles) -> Candles {
  {
    open: self.open.copy(),
    high: self.high.copy(),
    low: self.low.copy(),
    close: self.close.copy(),
  }
}

///|
/// Exact powers of ten `10^k` for `k = 0 .. 15`.
fn pow10(k : Int32) -> Double {
  let mut p = 1.0
  for _ in 0..<k {
    p = p * 10.0 // exact: every 10^k with k <= 22 is an f64
  }
  p
}

///|
fn is_digit(b : Byte) -> Bool {
  b >= b'0' && b <= b'9'
}

///|
/// Parse a signed decimal integer (`[-]digits`) such as a timestamp.
pub fn parse_int64(field : BytesView) -> Int64 raise ParseError {
  let len = field.length()
  let neg = len > 0 && field[0] == b'-'
  let start = if neg { 1 } else { 0 }
  if start >= len || len - start > 18 {
    raise ParseError(line=0, msg="bad integer")
  }
  let mut v = 0L
  for i in start..<len {
    let b = field[i]
    if !is_digit(b) {
      raise ParseError(line=0, msg="bad character in integer")
    }
    v = v * 10L + (b - b'0').to_int64()
  }
  if neg {
    -v
  } else {
    v
  }
}

///|
/// Parse `[-]digits[.digits]` exactly: `f64(m) / 10^k`, one IEEE division.
pub fn parse_decimal(field : BytesView) -> Double raise ParseError {
  let len = field.length()
  let neg = len > 0 && field[0] == b'-'
  let mut i = if neg { 1 } else { 0 }
  let mut m = 0L
  let mut int_digits = 0
  while i < len && is_digit(field[i]) {
    m = m * 10L + (field[i] - b'0').to_int64()
    int_digits += 1
    i += 1
    if m >= 1_000_000_000_000_000L {
      raise ParseError(line=0, msg="more than 15 significant digits")
    }
  }
  if int_digits == 0 {
    raise ParseError(line=0, msg="number without integer digits")
  }
  let mut k = 0
  if i < len {
    if field[i] != b'.' {
      raise ParseError(line=0, msg="bad character in number")
    }
    i += 1
    while i < len && is_digit(field[i]) {
      m = m * 10L + (field[i] - b'0').to_int64()
      k += 1
      i += 1
      if m >= 1_000_000_000_000_000L || k > 15 {
        raise ParseError(line=0, msg="more than 15 significant digits")
      }
    }
    if k == 0 || i < len {
      raise ParseError(line=0, msg="bad character in number")
    }
  }
  let mut v = m.to_double()
  if k > 0 {
    v = v / pow10(k)
  }
  if neg {
    -v
  } else {
    v
  }
}

///|
/// Positions of the 5 commas of a 6-field line.
fn split_fields(line : BytesView) -> FixedArray[Int32] raise ParseError {
  let commas = FixedArray::make(5, 0)
  let mut count = 0
  for i in 0..<line.length() {
    if line[i] == b',' {
      if count == 5 {
        raise ParseError(line=0, msg="more than 6 fields")
      }
      commas[count] = i
      count += 1
    }
  }
  if count != 5 {
    raise ParseError(line=0, msg="fewer than 6 fields")
  }
  commas
}

///|
/// Parse one candle line (no line terminator) into `(ts, open, high, low, close)`.
pub fn parse_line(
  line : BytesView,
) -> (Int64, Double, Double, Double, Double) raise ParseError {
  let c = split_fields(line)
  if c[4] + 1 >= line.length() {
    raise ParseError(line=0, msg="empty volume")
  }
  (
    parse_int64(line[0:c[0]]),
    parse_decimal(line[c[0] + 1:c[1]]),
    parse_decimal(line[c[1] + 1:c[2]]),
    parse_decimal(line[c[2] + 1:c[3]]),
    parse_decimal(line[c[3] + 1:c[4]]),
  )
}

///|
/// Parse a whole candle file. Empty lines are skipped, a `\r` before `\n` is
/// stripped, and timestamps must be strictly increasing.
pub fn parse_candles(data : BytesView) -> Candles raise ParseError {
  let open : Array[Double] = []
  let high : Array[Double] = []
  let low : Array[Double] = []
  let close : Array[Double] = []
  let mut prev_ts : Int64? = None
  let mut start = 0
  let mut lineno = 0
  while start < data.length() {
    lineno += 1
    let mut end = start
    while end < data.length() && data[end] != b'\n' {
      end += 1
    }
    let next = end + 1
    if end > start && data[end - 1] == b'\r' {
      end -= 1
    }
    if end > start {
      let (ts, o, h, l, c) = parse_line(data[start:end]) catch {
        ParseError(msg~, ..) => raise ParseError(line=lineno, msg~)
      }
      if prev_ts is Some(p) && ts <= p {
        raise ParseError(line=lineno, msg="timestamp not increasing")
      }
      prev_ts = Some(ts)
      open.push(o)
      high.push(h)
      low.push(l)
      close.push(c)
    }
    start = next
  }
  {
    open: FixedArray::from_array(open),
    high: FixedArray::from_array(high),
    low: FixedArray::from_array(low),
    close: FixedArray::from_array(close),
  }
}
