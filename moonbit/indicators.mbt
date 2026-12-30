// Indicators of SPEC section 4. Each writes `out[i]` for every valid bar `i`
// of a series of `close.length()` bars; earlier entries are left untouched.
// Every statement is one IEEE operation, in the order the SPEC gives.

///|
/// Period of the Wilder ATR.
pub const ATR_N : Int32 = 14

///|
/// EMA(n) of closes (4.1). First valid index `n - 1`.
pub fn ema(
  close : FixedArray[Double],
  n : Int32,
  out : FixedArray[Double],
) -> Unit {
  let bars = close.length()
  if bars < n {
    return
  }
  let mut s = 0.0
  for i in 0..<n {
    s = s + close[i]
  }
  out[n - 1] = s / n.to_double()
  let alpha = 2.0 / (n + 1).to_double()
  for i in n..<bars {
    let d = close[i] - out[i - 1]
    let m = alpha * d
    out[i] = out[i - 1] + m
  }
}

///|
/// True range of bar `i >= 1`: the largest of the three ranges.
fn true_range(c : Candles, i : Int32) -> Double {
  let r = c.high[i] - c.low[i]
  let a = (c.high[i] - c.close[i - 1]).abs()
  let b = (c.low[i] - c.close[i - 1]).abs()
  let mut m = r
  if a > m {
    m = a
  }
  if b > m {
    m = b
  }
  m
}

///|
/// Wilder ATR(14) (4.2). First valid index 14.
pub fn atr(c : Candles, out : FixedArray[Double]) -> Unit {
  let bars = c.length()
  if bars <= ATR_N {
    return
  }
  let mut s = 0.0
  for i in 1..<=ATR_N {
    s = s + true_range(c, i)
  }
  out[ATR_N] = s / 14.0
  for i in (ATR_N + 1)..<bars {
    let p = out[i - 1] * 13.0
    let q = p + true_range(c, i)
    out[i] = q / 14.0
  }
}

///|
/// RSI value from the average gain and loss.
pub fn rsi_value(ag : Double, al : Double) -> Double {
  if al == 0.0 {
    if ag == 0.0 {
      50.0
    } else {
      100.0
    }
  } else {
    let rs = ag / al
    let d = 1.0 + rs
    let f = 100.0 / d
    100.0 - f
  }
}

///|
/// Wilder RSI(n) of closes (4.3). First valid index `n`.
pub fn rsi(
  close : FixedArray[Double],
  n : Int32,
  out : FixedArray[Double],
) -> Unit {
  let bars = close.length()
  if bars <= n {
    return
  }
  let nf = n.to_double()
  let n1f = (n - 1).to_double()
  let mut sg = 0.0
  let mut sl = 0.0
  for i in 1..<=n {
    let d = close[i] - close[i - 1]
    sg = sg + (if d > 0.0 { d } else { 0.0 })
    sl = sl + (if d < 0.0 { -d } else { 0.0 })
  }
  let mut ag = sg / nf
  let mut al = sl / nf
  out[n] = rsi_value(ag, al)
  for i in (n + 1)..<bars {
    let d = close[i] - close[i - 1]
    let g = if d > 0.0 { d } else { 0.0 }
    let l = if d < 0.0 { -d } else { 0.0 }
    let pg = ag * n1f
    let qg = pg + g
    ag = qg / nf
    let pl = al * n1f
    let ql = pl + l
    al = ql / nf
    out[i] = rsi_value(ag, al)
  }
}

///|
/// Linear-regression slope over `len` bars, in bps of the close per bar (4.4).
/// Computed directly, O(len) per bar. First valid index `len - 1`.
pub fn slope(
  close : FixedArray[Double],
  len : Int32,
  out : FixedArray[Double],
) -> Unit {
  let half = (len - 1).to_double() / 2.0
  let w = FixedArray::makei(len, j => j.to_double() - half)
  let sxx = (len * (len * len - 1)).to_double() / 12.0
  for i in (len - 1)..<close.length() {
    let base = i - len + 1
    let mut acc = 0.0
    for j in 0..<len {
      let p = w[j] * close[base + j]
      acc = acc + p
    }
    let s = acc / sxx
    let a = s / close[i]
    out[i] = a * 10000.0
  }
}

///|
/// Breakout channel over the previous `b` bars, bar `i` excluded (4.5).
/// Computed directly, O(b) per bar. First valid index `b`.
pub fn channel(
  c : Candles,
  b : Int32,
  hh : FixedArray[Double],
  ll : FixedArray[Double],
) -> Unit {
  for i in b..<c.length() {
    let mut hi = c.high[i - b]
    let mut lo = c.low[i - b]
    for j in (i - b + 1)..<i {
      if c.high[j] > hi {
        hi = c.high[j]
      }
      if c.low[j] < lo {
        lo = c.low[j]
      }
    }
    hh[i] = hi
    ll[i] = lo
  }
}
