//// Indicators (SPEC section 4). Each returns an array of `bars` values; entries
//// before the first valid index are 0.0 and never read. Every formula is a
//// sequence of single f64 operations, in the order the SPEC states.

import gleam/float
import gleam/int
import gleam/list
import langbench/array.{type Array}

/// EMA(n) of the closes; first valid index `n - 1`. Needs `bars >= n`.
pub fn ema(close: Array(Float), bars: Int, n: Int) -> Array(Float) {
  let seed = sum_range(close, 0, n, 0.0) /. int.to_float(n)
  let alpha = 2.0 /. int.to_float(n + 1)
  ema_loop(close, bars, alpha, n, seed, [seed, ..list.repeat(0.0, n - 1)])
}

fn ema_loop(
  close: Array(Float),
  bars: Int,
  alpha: Float,
  i: Int,
  prev: Float,
  acc: List(Float),
) -> Array(Float) {
  case i < bars {
    False -> array.from_list(list.reverse(acc))
    True -> {
      let d = array.get(close, i) -. prev
      let m = alpha *. d
      let e = prev +. m
      ema_loop(close, bars, alpha, i + 1, e, [e, ..acc])
    }
  }
}

/// `0.0 + a[from] + ... + a[to - 1]`, in that order.
fn sum_range(a: Array(Float), from: Int, to: Int, acc: Float) -> Float {
  case from < to {
    True -> sum_range(a, from + 1, to, acc +. array.get(a, from))
    False -> acc
  }
}

/// True range of bar `i >= 1`: the largest of `H-L`, `|H-C[i-1]|`, `|L-C[i-1]|`.
pub fn true_range(
  high: Array(Float),
  low: Array(Float),
  close: Array(Float),
  i: Int,
) -> Float {
  let h = array.get(high, i)
  let l = array.get(low, i)
  let pc = array.get(close, i - 1)
  let r = h -. l
  let a = float.absolute_value(h -. pc)
  let b = float.absolute_value(l -. pc)
  let m = case a >. r {
    True -> a
    False -> r
  }
  case b >. m {
    True -> b
    False -> m
  }
}

/// Wilder ATR(14); first valid index 14. Needs `bars >= 15`.
pub fn atr(
  high: Array(Float),
  low: Array(Float),
  close: Array(Float),
  bars: Int,
) -> Array(Float) {
  let seed = atr_seed(high, low, close, 1, 0.0) /. 14.0
  atr_loop(high, low, close, bars, 15, seed, [seed, ..list.repeat(0.0, 14)])
}

fn atr_seed(
  high: Array(Float),
  low: Array(Float),
  close: Array(Float),
  i: Int,
  s: Float,
) -> Float {
  case i <= 14 {
    True ->
      atr_seed(high, low, close, i + 1, s +. true_range(high, low, close, i))
    False -> s
  }
}

fn atr_loop(
  high: Array(Float),
  low: Array(Float),
  close: Array(Float),
  bars: Int,
  i: Int,
  prev: Float,
  acc: List(Float),
) -> Array(Float) {
  case i < bars {
    False -> array.from_list(list.reverse(acc))
    True -> {
      let p = prev *. 13.0
      let q = p +. true_range(high, low, close, i)
      let a = q /. 14.0
      atr_loop(high, low, close, bars, i + 1, a, [a, ..acc])
    }
  }
}

/// Gain and loss of bar `i >= 1`.
fn change(close: Array(Float), i: Int) -> #(Float, Float) {
  let d = array.get(close, i) -. array.get(close, i - 1)
  case d >. 0.0, d <. 0.0 {
    True, _ -> #(d, 0.0)
    _, True -> #(0.0, float.negate(d))
    _, _ -> #(0.0, 0.0)
  }
}

/// RSI from the average gain and loss.
pub fn rsi_value(ag: Float, al: Float) -> Float {
  case al == 0.0, ag == 0.0 {
    True, True -> 50.0
    True, False -> 100.0
    False, _ -> {
      let rs = ag /. al
      let d = 1.0 +. rs
      let f = 100.0 /. d
      100.0 -. f
    }
  }
}

/// Wilder RSI(n) of the closes; first valid index `n`. Needs `bars > n`.
pub fn rsi(close: Array(Float), bars: Int, n: Int) -> Array(Float) {
  let #(sg, sl) = rsi_seed(close, n, 1, 0.0, 0.0)
  let nf = int.to_float(n)
  let ag = sg /. nf
  let al = sl /. nf
  let acc = [rsi_value(ag, al), ..list.repeat(0.0, n)]
  rsi_loop(close, bars, nf, int.to_float(n - 1), n + 1, ag, al, acc)
}

fn rsi_seed(
  close: Array(Float),
  n: Int,
  i: Int,
  sg: Float,
  sl: Float,
) -> #(Float, Float) {
  case i <= n {
    True -> {
      let #(g, l) = change(close, i)
      rsi_seed(close, n, i + 1, sg +. g, sl +. l)
    }
    False -> #(sg, sl)
  }
}

fn rsi_loop(
  close: Array(Float),
  bars: Int,
  nf: Float,
  n1f: Float,
  i: Int,
  ag: Float,
  al: Float,
  acc: List(Float),
) -> Array(Float) {
  case i < bars {
    False -> array.from_list(list.reverse(acc))
    True -> {
      let #(g, l) = change(close, i)
      let pg = ag *. n1f
      let qg = pg +. g
      let ag = qg /. nf
      let pl = al *. n1f
      let ql = pl +. l
      let al = ql /. nf
      rsi_loop(close, bars, nf, n1f, i + 1, ag, al, [rsi_value(ag, al), ..acc])
    }
  }
}

/// Linear-regression slope over `len` bars, in bps of the close per bar,
/// computed directly (O(len) per bar); first valid index `len - 1`.
pub fn slope(close: Array(Float), bars: Int, len: Int) -> Array(Float) {
  let half = int.to_float(len - 1) /. 2.0
  let weights =
    int.range(from: 0, to: len, with: [], run: fn(acc, j) {
      [int.to_float(j) -. half, ..acc]
    })
    |> list.reverse
    |> array.from_list
  let sxx = int.to_float(len * { len * len - 1 }) /. 12.0
  slope_loop(close, bars, weights, len, sxx, len - 1, list.repeat(0.0, len - 1))
}

fn slope_loop(
  close: Array(Float),
  bars: Int,
  weights: Array(Float),
  len: Int,
  sxx: Float,
  i: Int,
  acc: List(Float),
) -> Array(Float) {
  case i < bars {
    False -> array.from_list(list.reverse(acc))
    True -> {
      let dot = weighted_sum(close, weights, i - len + 1, 0, len, 0.0)
      let s = dot /. sxx
      let a = s /. array.get(close, i)
      let v = a *. 10_000.0
      slope_loop(close, bars, weights, len, sxx, i + 1, [v, ..acc])
    }
  }
}

/// `sum over j of w[j] * c[base + j]`, oldest bar first, each product rounded.
fn weighted_sum(
  close: Array(Float),
  weights: Array(Float),
  base: Int,
  j: Int,
  len: Int,
  acc: Float,
) -> Float {
  case j < len {
    True -> {
      let p = array.get(weights, j) *. array.get(close, base + j)
      weighted_sum(close, weights, base, j + 1, len, acc +. p)
    }
    False -> acc
  }
}

/// Highest high of the previous `b` bars (bar `i` excluded), scanned directly;
/// first valid index `b`.
pub fn channel_high(high: Array(Float), bars: Int, b: Int) -> Array(Float) {
  channel_loop(high, bars, b, b, True, list.repeat(0.0, b))
}

/// Lowest low of the previous `b` bars (bar `i` excluded), scanned directly;
/// first valid index `b`.
pub fn channel_low(low: Array(Float), bars: Int, b: Int) -> Array(Float) {
  channel_loop(low, bars, b, b, False, list.repeat(0.0, b))
}

fn channel_loop(
  values: Array(Float),
  bars: Int,
  b: Int,
  i: Int,
  highest: Bool,
  acc: List(Float),
) -> Array(Float) {
  case i < bars {
    False -> array.from_list(list.reverse(acc))
    True -> {
      let first = array.get(values, i - b)
      let v = case highest {
        True -> scan_max(values, i - b + 1, i, first)
        False -> scan_min(values, i - b + 1, i, first)
      }
      channel_loop(values, bars, b, i + 1, highest, [v, ..acc])
    }
  }
}

fn scan_max(values: Array(Float), j: Int, end: Int, best: Float) -> Float {
  case j < end {
    True -> {
      let v = array.get(values, j)
      case v >. best {
        True -> scan_max(values, j + 1, end, v)
        False -> scan_max(values, j + 1, end, best)
      }
    }
    False -> best
  }
}

fn scan_min(values: Array(Float), j: Int, end: Int, best: Float) -> Float {
  case j < end {
    True -> {
      let v = array.get(values, j)
      case v <. best {
        True -> scan_min(values, j + 1, end, v)
        False -> scan_min(values, j + 1, end, best)
      }
    }
    False -> best
  }
}
