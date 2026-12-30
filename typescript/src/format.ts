/** Number formatting and FNV-1a 64 hashing (SPEC sections 8.3 and 8.4). */

/** Raw 64 bits of an f64. */
export function f64Bits(x: number): bigint {
  const view = new DataView(new ArrayBuffer(8));
  view.setFloat64(0, x);
  return view.getBigUint64(0);
}

/** 16 lowercase hex digits of the f64 bits of x. */
export function f64Hex(x: number): string {
  return f64Bits(x).toString(16).padStart(16, "0");
}

/**
 * Formats x with exactly 6 decimals, correctly rounded (ties to even) from its exact binary value,
 * with `-` whenever the sign bit is set. Only finite values are expected.
 */
export function formatFixed6(x: number): string {
  const bits = f64Bits(x);
  const negative = bits >> 63n === 1n;
  const exp = Number((bits >> 52n) & 0x7ffn);
  const frac = bits & 0xfffffffffffffn;
  if (exp === 0x7ff) throw new RangeError("formatFixed6: non-finite value");
  const m = exp === 0 ? frac : frac | (1n << 52n);
  const shift = (exp === 0 ? -1074 : exp - 1075) + 6; // |x| * 10^6 = m * 15625 * 2^shift
  const p = m * 15625n;
  let q: bigint;
  if (shift >= 0) {
    q = p << BigInt(shift);
  } else {
    const s = BigInt(-shift);
    q = p >> s;
    const rem = p - (q << s);
    const half = 1n << (s - 1n);
    if (rem > half || (rem === half && (q & 1n) === 1n)) q += 1n;
  }
  const frac6 = (q % 1000000n).toString().padStart(6, "0");
  return `${negative ? "-" : ""}${q / 1000000n}.${frac6}`;
}

/** FNV-1a 64 state held as two unsigned 32-bit halves (avoids BigInt in the hot loop). */
export class Fnv64 {
  hi = 0xcbf29ce4;
  lo = 0x84222325;

  /** Feeds one byte: h ^= x; h *= 0x100000001b3 (mod 2^64). */
  byte(x: number): void {
    const lo = (this.lo ^ x) >>> 0;
    // prime = 2^40 + 0x1b3: h*prime = h*0x1b3 + (h << 40)
    const p = lo * 0x1b3; // < 2^41, exact
    const carry = Math.floor(p / 4294967296);
    this.lo = p >>> 0;
    this.hi = (Math.imul(this.hi, 0x1b3) + carry + ((lo << 8) >>> 0)) >>> 0;
  }

  /** Feeds a non-negative integer below 2^32 as 8 bytes little-endian (u64). */
  u64(v: number): void {
    for (let i = 0; i < 4; i++) this.byte((v >>> (8 * i)) & 0xff);
    for (let i = 0; i < 4; i++) this.byte(0);
  }

  /** Feeds another 64-bit hash (hi, lo) as 8 bytes little-endian. */
  hash(hi: number, lo: number): void {
    for (let i = 0; i < 4; i++) this.byte((lo >>> (8 * i)) & 0xff);
    for (let i = 0; i < 4; i++) this.byte((hi >>> (8 * i)) & 0xff);
  }
}

/** 16 lowercase hex digits of a hash given as two 32-bit halves. */
export function hashHex(hi: number, lo: number): string {
  return hi.toString(16).padStart(8, "0") + lo.toString(16).padStart(8, "0");
}
