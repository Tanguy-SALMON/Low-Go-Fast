"""Number formatting and the results file (SPEC section 8)."""

import struct

HEADER = (
    "sid,symbol,fast,slow,slope_len,slope_min_c,brk,rsi_n,rsi_hi,"
    "kstop_t,ktgt_t,hold,trades,wins,net_bps,net_bits,hash\n"
)


def format_bps(x):
    """Exact binary value of x correctly rounded to 6 decimals, ties to even (8.4).

    Integer method: |x| = num/den exactly; q = round_half_even(num * 10^6 / den).
    """
    num, den = abs(x).as_integer_ratio()
    q, r = divmod(num * 1_000_000, den)
    if 2 * r > den or (2 * r == den and q % 2 == 1):
        q += 1
    sign = "-" if struct.pack(">d", x)[0] & 0x80 else ""
    return f"{sign}{q // 1_000_000}.{q % 1_000_000:06d}"


def f64_bits(x):
    """The 64 bits of x as 16 lowercase hex digits."""
    return struct.pack(">d", x).hex()


def result_line(sid, symbol, st, res):
    """One results-file line for a unit."""
    fields = [str(sid), symbol, *map(str, st), str(res.trades), str(res.wins)]
    fields += [format_bps(res.net), f64_bits(res.net), f"{res.hash:016x}"]
    return ",".join(fields) + "\n"
