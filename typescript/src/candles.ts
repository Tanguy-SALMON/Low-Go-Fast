/** Candle loading and exact decimal parsing (SPEC section 3). */
import { readdirSync, readFileSync, statSync } from "node:fs";
import { join } from "node:path";

/** OHLC columns of one symbol; arrays may live in SharedArrayBuffers. */
export interface Candles {
  symbol: string;
  open: Float64Array;
  high: Float64Array;
  low: Float64Array;
  close: Float64Array;
}

/** Exact powers of ten 10^0 .. 10^15 (each exactly representable). */
const POW10: readonly number[] = [
  1.0, 10.0, 100.0, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15,
];

const COMMA = 0x2c;
const DOT = 0x2e;
const MINUS = 0x2d;
const ZERO = 0x30;
const NINE = 0x39;
const LF = 0x0a;
const CR = 0x0d;

/** Error raised for any malformed candle input. */
export class CandleError extends Error {
  override name = "CandleError";
}

/**
 * Parses `[-]digits[.digits]` from bytes [start, end) as f64(m) / 10^k, negated on `-`.
 * Throws CandleError on any bad character or more than 15 significant digits.
 */
export function parseDecimal(buf: Uint8Array, start: number, end: number): number {
  let i = start;
  const negative = i < end && buf[i] === MINUS;
  if (negative) i++;
  let m = 0;
  let digits = 0;
  let significant = 0;
  let fracDigits = 0;
  let seenDot = false;
  for (; i < end; i++) {
    const c = buf[i]!;
    if (c === DOT) {
      if (seenDot || digits === 0) throw new CandleError("bad decimal: misplaced dot");
      seenDot = true;
      continue;
    }
    if (c < ZERO || c > NINE) throw new CandleError(`bad decimal: character code ${c}`);
    digits++;
    if (seenDot) fracDigits++;
    if (significant > 0 || c !== ZERO) significant++;
    m = m * 10 + (c - ZERO); // exact: m stays below 10^15 < 2^53
  }
  if (digits === 0 || (seenDot && fracDigits === 0)) throw new CandleError("bad decimal: no digits");
  if (significant > 15 || fracDigits > 15) throw new CandleError("bad decimal: too many digits");
  const v = fracDigits === 0 ? m : m / POW10[fracDigits]!;
  return negative ? -v : v;
}

/** Parses a signed decimal integer from bytes [start, end). */
export function parseInteger(buf: Uint8Array, start: number, end: number): number {
  let i = start;
  const negative = i < end && buf[i] === MINUS;
  if (negative) i++;
  if (i === end) throw new CandleError("bad integer: no digits");
  let v = 0;
  for (; i < end; i++) {
    const c = buf[i]!;
    if (c < ZERO || c > NINE) throw new CandleError(`bad integer: character code ${c}`);
    v = v * 10 + (c - ZERO);
  }
  if (!Number.isSafeInteger(v)) throw new CandleError("bad integer: out of range");
  return negative ? -v : v;
}

/** Allocates a Float64Array of n entries on a SharedArrayBuffer so workers can read it. */
function sharedF64(n: number): Float64Array {
  return new Float64Array(new SharedArrayBuffer(n * Float64Array.BYTES_PER_ELEMENT));
}

/** Parses one CSV file's bytes into candles; throws CandleError with the line number on any violation. */
export function parseCsv(symbol: string, buf: Uint8Array): Candles {
  const o: number[] = [];
  const h: number[] = [];
  const l: number[] = [];
  const c: number[] = [];
  let prevTs = -Infinity;
  let lineNo = 0;
  let pos = 0;
  while (pos < buf.length) {
    lineNo++;
    let end = buf.indexOf(LF, pos);
    if (end < 0) end = buf.length;
    const next = end + 1;
    if (end > pos && buf[end - 1] === CR) end--;
    if (end === pos) {
      pos = next;
      continue;
    }
    const cuts: number[] = [pos - 1];
    for (let i = pos; i < end; i++) if (buf[i] === COMMA) cuts.push(i);
    cuts.push(end);
    try {
      if (cuts.length !== 7) throw new CandleError(`expected 6 fields, got ${cuts.length - 1}`);
      const ts = parseInteger(buf, cuts[0]! + 1, cuts[1]!);
      if (ts <= prevTs) throw new CandleError("timestamp not strictly increasing");
      prevTs = ts;
      o.push(parseDecimal(buf, cuts[1]! + 1, cuts[2]!));
      h.push(parseDecimal(buf, cuts[2]! + 1, cuts[3]!));
      l.push(parseDecimal(buf, cuts[3]! + 1, cuts[4]!));
      c.push(parseDecimal(buf, cuts[4]! + 1, cuts[5]!));
      if (cuts[6]! - cuts[5]! - 1 === 0) throw new CandleError("empty volume");
    } catch (err) {
      if (err instanceof CandleError) throw new CandleError(`${symbol} line ${lineNo}: ${err.message}`);
      throw err;
    }
    pos = next;
  }
  const n = c.length;
  const out: Candles = { symbol, open: sharedF64(n), high: sharedF64(n), low: sharedF64(n), close: sharedF64(n) };
  out.open.set(o);
  out.high.set(h);
  out.low.set(l);
  out.close.set(c);
  return out;
}

/** Byte-order comparison of two file names. */
function byteCompare(a: string, b: string): number {
  return Buffer.compare(Buffer.from(a), Buffer.from(b));
}

/** Loads every regular `*.csv` file of dir, sorted by name in byte order. */
export function loadCandles(dir: string): Candles[] {
  const names = readdirSync(dir)
    .filter((n) => n.endsWith(".csv") && statSync(join(dir, n)).isFile())
    .sort(byteCompare);
  if (names.length === 0) throw new CandleError(`no .csv files in ${dir}`);
  return names.map((n) => parseCsv(n.slice(0, -4), readFileSync(join(dir, n))));
}
