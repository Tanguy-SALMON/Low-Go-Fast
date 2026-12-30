"""Unit tests for parsing, indicators and number formatting."""

import unittest

from backtest.__main__ import parse_args
from backtest.candles import DataError, parse_csv, parse_price
from backtest.indicators import atr, channel, ema, rsi, rsi_value, slope
from backtest.output import format_bps
from backtest.simulate import FNV_OFFSET, hash_trade


class ParseTests(unittest.TestCase):
    def test_price_exact(self):
        self.assertEqual(parse_price(b"0.1902"), 1902 / 10000)
        self.assertEqual(parse_price(b"78151.78"), 7815178 / 100)
        self.assertEqual(parse_price(b"-12.5"), -12.5)
        self.assertEqual(parse_price(b"7"), 7.0)

    def test_price_rejects(self):
        for bad in (b"", b"1e5", b"1.", b".5", b"+1", b"1.2.3", b"--1", b" 1"):
            with self.assertRaises(DataError, msg=bad):
                parse_price(bad)

    def test_csv(self):
        o, h, l, c = parse_csv(b"1,1.0,2.0,0.5,1.5,9\r\n2,1.5,2,1,1.25,9\n")
        self.assertEqual((o, h, l, c), ([1.0, 1.5], [2.0, 2.0], [0.5, 1.0], [1.5, 1.25]))

    def test_csv_rejects(self):
        for bad in (b"1,1,1,1,1\n", b"1,1,1,1,1,\n", b"2,1,1,1,1,1\n2,1,1,1,1,1\n", b"x,1,1,1,1,1\n"):
            with self.assertRaises(DataError, msg=bad):
                parse_csv(bad)

    def test_args(self):
        self.assertEqual(parse_args(["d", "o", "10"]), ("d", "o", 10, 1))
        self.assertEqual(parse_args(["d", "o", "1", "16"]), ("d", "o", 1, 16))
        for bad in (["d", "o"], ["d", "o", "0"], ["d", "o", "1", "0"], ["d", "o", "x"], ["d", "o", "1", "2", "3"]):
            self.assertIsNone(parse_args(bad))


class IndicatorTests(unittest.TestCase):
    closes = [1.0, 2.0, 3.0, 2.0, 4.0, 5.0]

    def test_ema(self):
        e = ema(self.closes, 3)
        self.assertEqual(e[2], 2.0)
        self.assertEqual(e[3], 2.0)  # 2 + 0.5 * (2 - 2)
        self.assertEqual(e[4], 3.0)

    def test_atr(self):
        n = 3
        a = atr([2.0, 3.0, 4.0, 4.0, 5.0], [1.0, 1.0, 3.0, 2.0, 4.0], [1.5, 2.0, 3.5, 3.0, 4.5], n)
        self.assertEqual(a[3], (2.0 + 2.0 + 2.0) / 3.0)  # TR = 2, |4-2| = 2, 2
        self.assertEqual(a[4], (a[3] * 2.0 + 2.0) / 3.0)  # TR[4] = |5 - 3|

    def test_rsi(self):
        self.assertEqual(rsi_value(0.0, 0.0), 50.0)
        self.assertEqual(rsi_value(1.0, 0.0), 100.0)
        self.assertEqual(rsi_value(1.0, 1.0), 50.0)
        r = rsi(self.closes, 3)
        self.assertEqual(r[3], 100.0 - 100.0 / (1.0 + (2.0 / 3.0) / (1.0 / 3.0)))

    def test_slope(self):
        s = slope([1.0, 2.0, 3.0, 4.0], 3)
        self.assertEqual(s[2], 1.0 / 3.0 * 10000.0)
        self.assertEqual(s[3], 1.0 / 4.0 * 10000.0)

    def test_channel(self):
        hh, ll = channel([1.0, 5.0, 2.0, 3.0], [0.0, -1.0, 1.0, 2.0], 2)
        self.assertEqual(hh[2:], [5.0, 5.0])
        self.assertEqual(ll[2:], [-1.0, -1.0])


class FormatTests(unittest.TestCase):
    def test_vectors(self):
        vectors = [
            (0.0078125, "0.007812"),
            (-0.0078125, "-0.007812"),
            (2.5e-7, "0.000000"),
            (-2.5e-7, "-0.000000"),
            (5e-7, "0.000000"),
            (1.5e-6, "0.000002"),
            (123.4567885, "123.456789"),
            (-0.0, "-0.000000"),
            (1 / 3, "0.333333"),
            (-9375.958958, "-9375.958958"),
        ]
        for x, want in vectors:
            self.assertEqual(format_bps(x), want, msg=repr(x))

    def test_hash_empty_and_trade(self):
        self.assertEqual(f"{FNV_OFFSET:016x}", "cbf29ce484222325")
        self.assertNotEqual(hash_trade(FNV_OFFSET, 1, 2, 1), hash_trade(FNV_OFFSET, 1, 2, 2))


if __name__ == "__main__":
    unittest.main()
