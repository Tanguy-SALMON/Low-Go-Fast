"""Indicators of SPEC section 4; every step is one f64 operation, in the stated order.

Entries before an indicator's first valid index are 0.0 and never read.
"""

from functools import reduce
from operator import add, mul


def ema(closes, n):
    """EMA(n) of closes, seeded by the simple mean of the first n closes (4.1)."""
    out = [0.0] * len(closes)
    s = 0.0
    for i in range(n):
        s = s + closes[i]
    e = s / float(n)
    out[n - 1] = e
    alpha = 2.0 / float(n + 1)
    for i in range(n, len(closes)):
        d = closes[i] - e
        m = alpha * d
        e = e + m
        out[i] = e
    return out


def true_range(highs, lows, closes, i):
    """True range of bar i >= 1: the largest of the three ranges (4.2)."""
    r = highs[i] - lows[i]
    a = abs(highs[i] - closes[i - 1])
    b = abs(lows[i] - closes[i - 1])
    if a > r:
        r = a
    if b > r:
        r = b
    return r


def atr(highs, lows, closes, n=14):
    """Wilder ATR(n), first valid at index n (4.2)."""
    out = [0.0] * len(closes)
    s = 0.0
    for i in range(1, n + 1):
        s = s + true_range(highs, lows, closes, i)
    a = s / float(n)
    out[n] = a
    k = float(n - 1)
    nf = float(n)
    for i in range(n + 1, len(closes)):
        p = a * k
        q = p + true_range(highs, lows, closes, i)
        a = q / nf
        out[i] = a
    return out


def rsi_value(ag, al):
    """RSI from the average gain and loss (4.3)."""
    if al == 0.0:
        return 50.0 if ag == 0.0 else 100.0
    rs = ag / al
    d = 1.0 + rs
    f = 100.0 / d
    return 100.0 - f


def rsi(closes, n):
    """Wilder RSI(n) of closes, first valid at index n (4.3)."""
    out = [0.0] * len(closes)
    sg = 0.0
    sl = 0.0
    for i in range(1, n + 1):
        d = closes[i] - closes[i - 1]
        sg = sg + (d if d > 0.0 else 0.0)
        sl = sl + (-d if d < 0.0 else 0.0)
    nf = float(n)
    k = float(n - 1)
    ag = sg / nf
    al = sl / nf
    out[n] = rsi_value(ag, al)
    for i in range(n + 1, len(closes)):
        d = closes[i] - closes[i - 1]
        pg = ag * k
        qg = pg + (d if d > 0.0 else 0.0)
        ag = qg / nf
        pl = al * k
        ql = pl + (-d if d < 0.0 else 0.0)
        al = ql / nf
        out[i] = rsi_value(ag, al)
    return out


def slope(closes, length):
    """Linear-regression slope over `length` closes, in bps of the close per bar (4.4).

    Computed directly, O(length) per bar; reduce(add, ..., 0.0) is a plain
    left-to-right sum, one rounding per addition (unlike the compensated sum()).
    """
    out = [0.0] * len(closes)
    half = float(length - 1) / 2.0
    w = [float(j) - half for j in range(length)]
    sxx = float(length * (length * length - 1)) / 12.0
    for i in range(length - 1, len(closes)):
        base = i - length + 1
        acc = reduce(add, map(mul, w, closes[base : i + 1]), 0.0)
        s = acc / sxx
        a = s / closes[i]
        out[i] = a * 10000.0
    return out


def channel(highs, lows, b):
    """Highest high and lowest low of the previous b bars, bar i excluded (4.5).

    Computed directly: a scan of b bars for each i.
    """
    hh = [0.0] * len(highs)
    ll = [0.0] * len(lows)
    for i in range(b, len(highs)):
        hi = highs[i - b]
        lo = lows[i - b]
        for j in range(i - b + 1, i):
            h = highs[j]
            if h > hi:
                hi = h
            v = lows[j]
            if v < lo:
                lo = v
        hh[i] = hi
        ll[i] = lo
    return hh, ll
