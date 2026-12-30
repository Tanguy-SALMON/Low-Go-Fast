import assert from "node:assert/strict";
import { test } from "node:test";
import { atr14, channel, ema, rsi, rsiValue, slope } from "./indicators.js";

const f = (xs: number[]) => Float64Array.from(xs);

test("ema seeds with the mean then smooths", () => {
  const out = new Float64Array(4);
  ema(f([1, 2, 3, 7]), 3, out);
  assert.equal(out[2], 2);
  assert.equal(out[3], 2 + 0.5 * (7 - 2));
});

test("atr14 is the mean of the first 14 true ranges, then Wilder", () => {
  const n = 16;
  const high = new Float64Array(n).fill(2);
  const low = new Float64Array(n).fill(1);
  const close = new Float64Array(n).fill(1.5);
  high[15] = 5; // TR = |5 - 1.5| vs 5 - 1 = 4
  const out = new Float64Array(n);
  atr14(high, low, close, out);
  assert.equal(out[14], 1);
  assert.equal(out[15], (13 + 4) / 14);
});

test("rsi special cases and a mixed series", () => {
  assert.equal(rsiValue(0, 0), 50);
  assert.equal(rsiValue(1, 0), 100);
  assert.equal(rsiValue(1, 1), 50);
  const out = new Float64Array(4);
  rsi(f([1, 2, 1, 3]), 2, out);
  assert.equal(out[2], 50); // AG = AL = 0.5
  assert.equal(out[3], 100 - 100 / (1 + 1.25 / 0.25));
});

test("slope of a straight line", () => {
  const out = new Float64Array(5);
  slope(f([1, 2, 3, 4, 5]), 5, new Float64Array(5), out);
  assert.equal(out[4], (1 / 5) * 10000);
});

test("channel excludes the current bar", () => {
  const hh = new Float64Array(4);
  const ll = new Float64Array(4);
  channel(f([1, 5, 2, 9]), f([0, -3, 1, -9]), 2, hh, ll);
  assert.deepEqual([hh[2], hh[3], ll[2], ll[3]], [5, 5, -3, -3]);
});
