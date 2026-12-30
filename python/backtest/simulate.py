"""Settings grid (SPEC section 6) and the per-unit simulation (section 5)."""

from collections import namedtuple
from itertools import product

from backtest.indicators import atr, channel, ema, rsi, slope

FNV_OFFSET = 0xCBF29CE484222325
FNV_PRIME = 0x100000001B3
MASK64 = 0xFFFFFFFFFFFFFFFF

Setting = namedtuple(
    "Setting",
    "fast slow slope_len slope_min_c brk rsi_n rsi_hi kstop_t ktgt_t hold",
)

GRID_VALUES = (
    (5, 10, 20),
    (50, 100, 200),
    (20, 40),
    (10, 40),
    (20, 40),
    (9, 14),
    (70, 80),
    (15, 25),
    (20, 40),
    (60, 240),
)

Result = namedtuple("Result", "trades wins net hash")


def grid():
    """All 2304 settings in generation order (index = sid)."""
    return [Setting(*values) for values in product(*GRID_VALUES)]


def fnv_bytes(h, data):
    """FNV-1a 64 of `data` (bytes) continuing from hash `h`."""
    for x in data:
        h = ((h ^ x) * FNV_PRIME) & MASK64
    return h


def hash_trade(h, ei, t, side_byte):
    """Feed one trade (entry index, exit index as u64 LE, side byte) to the hash."""
    data = ei.to_bytes(8, "little") + t.to_bytes(8, "little") + bytes((side_byte,))
    return fnv_bytes(h, data)


def run_unit(candles, st):
    """Recompute every indicator from the candles, then simulate one setting."""
    opens, highs, lows, closes = candles
    ef = ema(closes, st.fast)
    es = ema(closes, st.slow)
    av = atr(highs, lows, closes)
    rv = rsi(closes, st.rsi_n)
    sv = slope(closes, st.slope_len)
    hh, ll = channel(highs, lows, st.brk)
    return simulate(opens, highs, lows, closes, st, ef, es, av, rv, sv, hh, ll)


def simulate(opens, highs, lows, closes, st, ef, es, av, rv, sv, hh, ll):
    """Section 5: manage the open position, then look for a signal, bar by bar."""
    n_bars = len(closes)
    smin = float(st.slope_min_c) / 100.0
    neg_smin = -smin
    rsi_hi_f = float(st.rsi_hi)
    rsi_lo_f = float(100 - st.rsi_hi)
    ks = float(st.kstop_t) / 10.0
    kt = float(st.ktgt_t) / 10.0
    hold = st.hold
    warm = max(st.slow - 1, st.fast - 1, 14, st.rsi_n, st.slope_len - 1, st.brk)
    last = n_bars - 1

    side = 0
    ei = 0
    entry = stop = target = 0.0
    trades = wins = 0
    net = 0.0
    h = FNV_OFFSET

    for t in range(n_bars):
        if side != 0:
            o = opens[t]
            px = None
            if side == 1:
                if o <= stop:
                    px = o
                elif lows[t] <= stop:
                    px = stop
                elif o >= target:
                    px = o
                elif highs[t] >= target:
                    px = target
            else:
                if o >= stop:
                    px = o
                elif highs[t] >= stop:
                    px = stop
                elif o <= target:
                    px = o
                elif lows[t] <= target:
                    px = target
            if px is None and (t - ei + 1 >= hold or t == last):
                px = closes[t]
            if px is not None:
                d = px - entry if side == 1 else entry - px
                q = d / entry
                g = q * 10000.0
                pnl = g - 10.0
                trades += 1
                if pnl > 0.0:
                    wins += 1
                net = net + pnl
                h = hash_trade(h, ei, t, 1 if side == 1 else 2)
                side = 0
        if side == 0 and warm <= t < last and av[t] > 0.0:
            new_side = 0
            if (
                ef[t] > es[t]
                and sv[t] > smin
                and rv[t] < rsi_hi_f
                and closes[t] > hh[t]
            ):
                new_side = 1
            elif (
                ef[t] < es[t]
                and sv[t] < neg_smin
                and rv[t] > rsi_lo_f
                and closes[t] < ll[t]
            ):
                new_side = -1
            if new_side != 0:
                side = new_side
                ei = t + 1
                entry = opens[t + 1]
                ds = ks * av[t]
                dt = kt * av[t]
                if side == 1:
                    stop = entry - ds
                    target = entry + dt
                else:
                    stop = entry + ds
                    target = entry - dt
    return Result(trades, wins, net, h)
