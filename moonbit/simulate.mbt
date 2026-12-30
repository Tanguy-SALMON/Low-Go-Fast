///|
/// FNV-1a 64 offset basis.
pub const FNV_OFFSET : UInt64 = 0xcbf29ce484222325UL

///|
/// FNV-1a 64 prime.
pub const FNV_PRIME : UInt64 = 0x100000001b3UL

///|
/// Feed one byte (the low 8 bits of `x`) to an FNV-1a 64 hash.
pub fn fnv_byte(h : UInt64, x : UInt64) -> UInt64 {
  (h ^ (x & 0xffUL)) * FNV_PRIME
}

///|
/// Feed `v` as 8 bytes, little-endian.
pub fn fnv_u64(h : UInt64, v : UInt64) -> UInt64 {
  let mut h = h
  for i in 0..<8 {
    h = fnv_byte(h, v >> (8 * i))
  }
  h
}

///|
/// Result of one unit (one setting on one symbol).
#derive(Debug, Eq)
pub(all) struct UnitResult {
  trades : Int32
  wins : Int32
  net : Double
  hash : UInt64
}

///|
/// Indicator arrays, allocated once per worker and reused by every unit.
pub struct Scratch {
  ema_fast : FixedArray[Double]
  ema_slow : FixedArray[Double]
  atr : FixedArray[Double]
  rsi : FixedArray[Double]
  slope : FixedArray[Double]
  hh : FixedArray[Double]
  ll : FixedArray[Double]
}

///|
/// Scratch space for series of up to `bars` bars.
pub fn Scratch::new(bars : Int32) -> Scratch {
  {
    ema_fast: FixedArray::make(bars, 0.0),
    ema_slow: FixedArray::make(bars, 0.0),
    atr: FixedArray::make(bars, 0.0),
    rsi: FixedArray::make(bars, 0.0),
    slope: FixedArray::make(bars, 0.0),
    hh: FixedArray::make(bars, 0.0),
    ll: FixedArray::make(bars, 0.0),
  }
}

///|
/// Recompute every indicator of section 4 for one setting.
fn compute_indicators(c : Candles, s : Setting, x : Scratch) -> Unit {
  ema(c.close, s.fast, x.ema_fast)
  ema(c.close, s.slow, x.ema_slow)
  atr(c, x.atr)
  rsi(c.close, s.rsi_n, x.rsi)
  slope(c.close, s.slope_len, x.slope)
  channel(c, s.brk, x.hh, x.ll)
}

///|
/// First bar at which every indicator is valid.
fn warm_up(s : Setting) -> Int32 {
  let mut w = s.slow - 1
  for v in [s.fast - 1, ATR_N, s.rsi_n, s.slope_len - 1, s.brk] {
    if v > w {
      w = v
    }
  }
  w
}

///|
/// Run one unit: recompute the indicators, then simulate (SPEC section 5).
pub fn run_unit(c : Candles, s : Setting, x : Scratch) -> UnitResult {
  compute_indicators(c, s, x)
  let o = c.open
  let h = c.high
  let l = c.low
  let cl = c.close
  let bars = c.length()
  let smin = s.slope_min_c.to_double() / 100.0
  let rsi_hi_f = s.rsi_hi.to_double()
  let rsi_lo_f = (100 - s.rsi_hi).to_double()
  let ks = s.kstop_t.to_double() / 10.0
  let kt = s.ktgt_t.to_double() / 10.0
  let warm = warm_up(s)
  let mut side = 0
  let mut ei = 0
  let mut entry = 0.0
  let mut stop = 0.0
  let mut target = 0.0
  let mut trades = 0
  let mut wins = 0
  let mut net = 0.0
  let mut hash = FNV_OFFSET
  for t in 0..<bars {
    // Step 1: manage an open position.
    if side != 0 {
      let long = side == 1
      let px = if (long && o[t] <= stop) || (!long && o[t] >= stop) {
        Some(o[t])
      } else if (long && l[t] <= stop) || (!long && h[t] >= stop) {
        Some(stop)
      } else if (long && o[t] >= target) || (!long && o[t] <= target) {
        Some(o[t])
      } else if (long && h[t] >= target) || (!long && l[t] <= target) {
        Some(target)
      } else if t - ei + 1 >= s.hold || t == bars - 1 {
        Some(cl[t])
      } else {
        None
      }
      if px is Some(px) {
        let d = if long { px - entry } else { entry - px }
        let q = d / entry
        let g = q * 10000.0
        let n = g - 10.0
        trades += 1
        if n > 0.0 {
          wins += 1
        }
        net = net + n
        hash = fnv_u64(hash, ei.to_uint64())
        hash = fnv_u64(hash, t.to_uint64())
        hash = fnv_byte(hash, if long { 1UL } else { 2UL })
        side = 0
      }
    }
    // Step 2: signal on the close of bar t.
    if side == 0 && t >= warm && t <= bars - 2 && x.atr[t] > 0.0 {
      let ef = x.ema_fast[t]
      let es = x.ema_slow[t]
      let sl = x.slope[t]
      let r = x.rsi[t]
      if ef > es && sl > smin && r < rsi_hi_f && cl[t] > x.hh[t] {
        side = 1
      } else if ef < es && sl < -smin && r > rsi_lo_f && cl[t] < x.ll[t] {
        side = -1
      }
      if side != 0 {
        ei = t + 1
        entry = o[t + 1]
        let ds = ks * x.atr[t]
        let dt = kt * x.atr[t]
        if side == 1 {
          stop = entry - ds
          target = entry + dt
        } else {
          stop = entry + ds
          target = entry - dt
        }
      }
    }
  }
  { trades, wins, net, hash, }
}
