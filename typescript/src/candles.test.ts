import assert from "node:assert/strict";
import { test } from "node:test";
import { CandleError, parseCsv, parseDecimal } from "./candles.js";

const bytes = (s: string) => Buffer.from(s);
const dec = (s: string) => parseDecimal(bytes(s), 0, s.length);

test("parseDecimal matches the correctly rounded value", () => {
  assert.equal(dec("0.1902"), 0.1902);
  assert.equal(dec("-12.5"), -12.5);
  assert.equal(dec("42"), 42);
  assert.equal(dec("123456.7890123"), 123456.7890123);
  assert.ok(Object.is(dec("-0.0"), -0));
});

test("parseDecimal rejects malformed numbers", () => {
  for (const s of ["", "-", "1.", ".5", "1.2.3", "1e5", "+1", "1 ", "1234567890123456"]) {
    assert.throws(() => dec(s), CandleError, s);
  }
});

test("parseCsv reads rows, strips CR, skips empty lines", () => {
  const c = parseCsv("X", bytes("1,1.5,2,1,1.75,10\r\n\n2,1.75,2.5,1.5,2,3\n"));
  assert.equal(c.symbol, "X");
  assert.deepEqual([...c.open], [1.5, 1.75]);
  assert.deepEqual([...c.high], [2, 2.5]);
  assert.deepEqual([...c.low], [1, 1.5]);
  assert.deepEqual([...c.close], [1.75, 2]);
});

test("parseCsv rejects bad rows", () => {
  assert.throws(() => parseCsv("X", bytes("1,1,1,1,1\n")), /6 fields/);
  assert.throws(() => parseCsv("X", bytes("1,1,1,1,1,1,1\n")), /6 fields/);
  assert.throws(() => parseCsv("X", bytes("1,1,1,1,1,\n")), /empty volume/);
  assert.throws(() => parseCsv("X", bytes("2,1,1,1,1,1\n2,1,1,1,1,1\n")), /line 2: timestamp/);
  assert.throws(() => parseCsv("X", bytes("1,1,a,1,1,1\n")), CandleError);
});
