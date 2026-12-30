/**
 * Indicators of SPEC section 4. Each fills `out` for indices >= its first valid index;
 * earlier entries are left untouched and never read. Every step is one f64 operation, in spec order.
 */

/** EMA(n) of closes; first valid index n - 1. */
export function ema(close: Float64Array, n: number, out: Float64Array): void {
  const len = close.length;
  if (len < n) return;
  let s = 0.0;
  for (let i = 0; i < n; i++) s = s + close[i]!;
  out[n - 1] = s / n;
  const alpha = 2.0 / (n + 1);
  for (let i = n; i < len; i++) {
    const d = close[i]! - out[i - 1]!;
    const m = alpha * d;
    out[i] = out[i - 1]! + m;
  }
}

/** True range at bar i >= 1: largest of H-L, |H-Cprev|, |L-Cprev|. */
function trueRange(high: Float64Array, low: Float64Array, close: Float64Array, i: number): number {
  const r = high[i]! - low[i]!;
  const a = Math.abs(high[i]! - close[i - 1]!);
  const b = Math.abs(low[i]! - close[i - 1]!);
  let m = r;
  if (a > m) m = a;
  if (b > m) m = b;
  return m;
}

/** Wilder ATR(14); first valid index 14. */
export function atr14(high: Float64Array, low: Float64Array, close: Float64Array, out: Float64Array): void {
  const len = close.length;
  if (len < 15) return;
  let s = 0.0;
  for (let i = 1; i <= 14; i++) s = s + trueRange(high, low, close, i);
  out[14] = s / 14.0;
  for (let i = 15; i < len; i++) {
    const p = out[i - 1]! * 13.0;
    const q = p + trueRange(high, low, close, i);
    out[i] = q / 14.0;
  }
}

/** RSI from average gain and loss. */
export function rsiValue(ag: number, al: number): number {
  if (al === 0.0) return ag === 0.0 ? 50.0 : 100.0;
  const rs = ag / al;
  const d = 1.0 + rs;
  const f = 100.0 / d;
  return 100.0 - f;
}

/** Wilder RSI(n) of closes; first valid index n. */
export function rsi(close: Float64Array, n: number, out: Float64Array): void {
  const len = close.length;
  if (len < n + 1) return;
  let sg = 0.0;
  let sl = 0.0;
  for (let i = 1; i <= n; i++) {
    const d = close[i]! - close[i - 1]!;
    sg = sg + (d > 0.0 ? d : 0.0);
    sl = sl + (d < 0.0 ? -d : 0.0);
  }
  const nf = n;
  const n1 = n - 1;
  let ag = sg / nf;
  let al = sl / nf;
  out[n] = rsiValue(ag, al);
  for (let i = n + 1; i < len; i++) {
    const d = close[i]! - close[i - 1]!;
    const g = d > 0.0 ? d : 0.0;
    const l = d < 0.0 ? -d : 0.0;
    const pg = ag * n1;
    const qg = pg + g;
    ag = qg / nf;
    const pl = al * n1;
    const ql = pl + l;
    al = ql / nf;
    out[i] = rsiValue(ag, al);
  }
}

/** Linear-regression slope over len bars in bps of the close per bar, computed directly in O(len) per bar. */
export function slope(close: Float64Array, len: number, weights: Float64Array, out: Float64Array): void {
  const total = close.length;
  const half = (len - 1) / 2.0;
  for (let j = 0; j < len; j++) weights[j] = j - half;
  const sxx = (len * (len * len - 1)) / 12.0;
  for (let i = len - 1; i < total; i++) {
    const base = i - len + 1;
    let acc = 0.0;
    for (let j = 0; j < len; j++) {
      const p = weights[j]! * close[base + j]!;
      acc = acc + p;
    }
    const s = acc / sxx;
    const a = s / close[i]!;
    out[i] = a * 10000.0;
  }
}

/** Breakout channel over the previous b bars (bar i excluded), scanned directly in O(b) per bar. */
export function channel(
  high: Float64Array,
  low: Float64Array,
  b: number,
  hh: Float64Array,
  ll: Float64Array,
): void {
  const len = high.length;
  for (let i = b; i < len; i++) {
    let mx = high[i - b]!;
    let mn = low[i - b]!;
    for (let j = i - b + 1; j < i; j++) {
      if (high[j]! > mx) mx = high[j]!;
      if (low[j]! < mn) mn = low[j]!;
    }
    hh[i] = mx;
    ll[i] = mn;
  }
}
