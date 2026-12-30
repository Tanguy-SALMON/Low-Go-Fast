/** Parameter grid (SPEC section 6) and the per-unit simulation (SPEC section 5). */
import type { Candles } from "./candles.js";
import { Fnv64 } from "./format.js";
import { atr14, channel, ema, rsi, slope } from "./indicators.js";

/** One grid setting; field order matches the results file. */
export interface Setting {
  sid: number;
  fast: number;
  slow: number;
  slopeLen: number;
  slopeMinC: number;
  brk: number;
  rsiN: number;
  rsiHi: number;
  kstopT: number;
  ktgtT: number;
  hold: number;
}

/** Result of one unit (one setting on one symbol). */
export interface UnitResult {
  trades: number;
  wins: number;
  net: number;
  hashHi: number;
  hashLo: number;
}

/** Builds the 2,304 settings in generation order (first field outermost). */
export function buildGrid(): Setting[] {
  const grid: Setting[] = [];
  for (const fast of [5, 10, 20])
    for (const slow of [50, 100, 200])
      for (const slopeLen of [20, 40])
        for (const slopeMinC of [10, 40])
          for (const brk of [20, 40])
            for (const rsiN of [9, 14])
              for (const rsiHi of [70, 80])
                for (const kstopT of [15, 25])
                  for (const ktgtT of [20, 40])
                    for (const hold of [60, 240])
                      grid.push({ sid: grid.length, fast, slow, slopeLen, slopeMinC, brk, rsiN, rsiHi, kstopT, ktgtT, hold });
  return grid;
}

/** Per-worker scratch arrays, reused across units. */
export class Scratch {
  readonly emaFast: Float64Array;
  readonly emaSlow: Float64Array;
  readonly atr: Float64Array;
  readonly rsi: Float64Array;
  readonly slope: Float64Array;
  readonly hh: Float64Array;
  readonly ll: Float64Array;
  readonly weights = new Float64Array(64);

  /** Allocates arrays able to hold maxBars entries. */
  constructor(maxBars: number) {
    this.emaFast = new Float64Array(maxBars);
    this.emaSlow = new Float64Array(maxBars);
    this.atr = new Float64Array(maxBars);
    this.rsi = new Float64Array(maxBars);
    this.slope = new Float64Array(maxBars);
    this.hh = new Float64Array(maxBars);
    this.ll = new Float64Array(maxBars);
  }
}

/** Recomputes every indicator for one setting on one symbol and runs the simulation. */
export function runUnit(c: Candles, s: Setting, sc: Scratch): UnitResult {
  const { open: O, high: H, low: L, close: C } = c;
  const n = C.length;
  ema(C, s.fast, sc.emaFast);
  ema(C, s.slow, sc.emaSlow);
  atr14(H, L, C, sc.atr);
  rsi(C, s.rsiN, sc.rsi);
  slope(C, s.slopeLen, sc.weights, sc.slope);
  channel(H, L, s.brk, sc.hh, sc.ll);
  const EF = sc.emaFast, ES = sc.emaSlow, A = sc.atr, R = sc.rsi, S = sc.slope, HH = sc.hh, LL = sc.ll;

  const smin = s.slopeMinC / 100.0;
  const nsmin = -smin;
  const rsiHiF = s.rsiHi;
  const rsiLoF = 100 - s.rsiHi;
  const ks = s.kstopT / 10.0;
  const kt = s.ktgtT / 10.0;
  const hold = s.hold;
  const warm = Math.max(s.slow - 1, s.fast - 1, 14, s.rsiN, s.slopeLen - 1, s.brk);

  let side = 0;
  let ei = 0;
  let entry = 0.0;
  let stop = 0.0;
  let target = 0.0;
  let trades = 0;
  let wins = 0;
  let net = 0.0;
  const hash = new Fnv64();

  for (let t = 0; t < n; t++) {
    if (side !== 0) {
      const o = O[t]!;
      let px = 0.0;
      let fired = true;
      if (side === 1) {
        if (o <= stop) px = o;
        else if (L[t]! <= stop) px = stop;
        else if (o >= target) px = o;
        else if (H[t]! >= target) px = target;
        else if (t - ei + 1 >= hold || t === n - 1) px = C[t]!;
        else fired = false;
      } else {
        if (o >= stop) px = o;
        else if (H[t]! >= stop) px = stop;
        else if (o <= target) px = o;
        else if (L[t]! <= target) px = target;
        else if (t - ei + 1 >= hold || t === n - 1) px = C[t]!;
        else fired = false;
      }
      if (fired) {
        const d = side === 1 ? px - entry : entry - px;
        const q = d / entry;
        const g = q * 10000.0;
        const nb = g - 10.0;
        trades++;
        if (nb > 0.0) wins++;
        net = net + nb;
        hash.u64(ei);
        hash.u64(t);
        hash.byte(side === 1 ? 1 : 2);
        side = 0;
      }
    }
    if (side === 0 && t >= warm && t <= n - 2 && A[t]! > 0.0) {
      const ct = C[t]!;
      if (EF[t]! > ES[t]! && S[t]! > smin && R[t]! < rsiHiF && ct > HH[t]!) side = 1;
      else if (EF[t]! < ES[t]! && S[t]! < nsmin && R[t]! > rsiLoF && ct < LL[t]!) side = -1;
      if (side !== 0) {
        ei = t + 1;
        entry = O[t + 1]!;
        const ds = ks * A[t]!;
        const dt = kt * A[t]!;
        if (side === 1) {
          stop = entry - ds;
          target = entry + dt;
        } else {
          stop = entry + ds;
          target = entry - dt;
        }
      }
    }
  }
  return { trades, wins, net, hashHi: hash.hi, hashLo: hash.lo };
}

/** Shared work queue and result slots; every array may live in a SharedArrayBuffer. */
export interface WorkQueue {
  /** Unit numbers u to run, in unit order. */
  units: Int32Array;
  /** Next index into `units` to claim (Atomics). */
  counter: Int32Array;
  /** Per slot: trades, wins, net. */
  resF64: Float64Array;
  /** Per slot: hash hi, hash lo. */
  resU32: Uint32Array;
}

/** Allocates a queue for the given unit numbers on shared memory. */
export function makeQueue(units: number[]): WorkQueue {
  const sab = (bytes: number) => new SharedArrayBuffer(bytes);
  const q: WorkQueue = {
    units: new Int32Array(sab(units.length * 4)),
    counter: new Int32Array(sab(4)),
    resF64: new Float64Array(sab(units.length * 3 * 8)),
    resU32: new Uint32Array(sab(units.length * 2 * 4)),
  };
  q.units.set(units);
  return q;
}

/** Claims units from the queue until it is empty, writing each result to its own slot. */
export function drainQueue(candles: Candles[], grid: Setting[], q: WorkQueue): void {
  let maxBars = 0;
  for (const c of candles) if (c.close.length > maxBars) maxBars = c.close.length;
  const scratch = new Scratch(maxBars);
  const nsym = candles.length;
  for (;;) {
    const slot = Atomics.add(q.counter, 0, 1);
    if (slot >= q.units.length) return;
    const u = q.units[slot]!;
    const r = runUnit(candles[u % nsym]!, grid[Math.floor(u / nsym)]!, scratch);
    q.resF64[slot * 3] = r.trades;
    q.resF64[slot * 3 + 1] = r.wins;
    q.resF64[slot * 3 + 2] = r.net;
    q.resU32[slot * 2] = r.hashHi;
    q.resU32[slot * 2 + 1] = r.hashLo;
  }
}
