import assert from "node:assert/strict";
import { test } from "node:test";
import { f64Hex, Fnv64, formatFixed6, hashHex } from "./format.js";

test("formatFixed6 passes the SPEC 8.4 vectors", () => {
  const cases: [number, string][] = [
    [0.0078125, "0.007812"],
    [-0.0078125, "-0.007812"],
    [2.5e-7, "0.000000"],
    [-2.5e-7, "-0.000000"],
    [5e-7, "0.000000"],
    [1.5e-6, "0.000002"],
    [123.4567885, "123.456789"],
    [-0.0, "-0.000000"],
    [1 / 3, "0.333333"],
    [-9375.958958, "-9375.958958"],
    [1e20, "100000000000000000000.000000"],
  ];
  for (const [x, want] of cases) assert.equal(formatFixed6(x), want, String(x));
});

test("f64Hex gives the raw bits", () => {
  assert.equal(f64Hex(1.0), "3ff0000000000000");
  assert.equal(f64Hex(-0.0), "8000000000000000");
});

test("Fnv64 matches a BigInt reference", () => {
  const ref = (data: number[]) => {
    let h = 0xcbf29ce484222325n;
    for (const x of data) h = ((h ^ BigInt(x)) * 0x100000001b3n) & 0xffffffffffffffffn;
    return h.toString(16).padStart(16, "0");
  };
  const h = new Fnv64();
  assert.equal(hashHex(h.hi, h.lo), "cbf29ce484222325");
  h.u64(453385);
  h.u64(0xffffffff);
  h.byte(2);
  const bytes = [0x09, 0xeb, 0x06, 0, 0, 0, 0, 0, 0xff, 0xff, 0xff, 0xff, 0, 0, 0, 0, 2];
  assert.equal(hashHex(h.hi, h.lo), ref(bytes));
});
