"""Loading and exact parsing of the candle files (SPEC section 3)."""

import os

# Exact f64 powers of ten, 10^0 .. 10^15.
POW10 = [float(10**k) for k in range(16)]


class DataError(Exception):
    """A candle file violates the format of SPEC section 3."""


def parse_price(field):
    """Parse `[-]digits[.digits]` (bytes) exactly: f64(m) / 10^k, negated if signed."""
    neg = field.startswith(b"-")
    body = field[1:] if neg else field
    whole, dot, frac = body.partition(b".")
    digits = whole + frac
    if (
        not whole.isdigit()
        or (dot and not frac.isdigit())
        or len(digits.lstrip(b"0")) > 15
    ):
        raise DataError(f"bad price {field!r}")
    value = float(int(digits))
    if frac:
        value = value / POW10[len(frac)]
    return -value if neg else value


def parse_int(field):
    """Parse a signed decimal integer (bytes), ASCII digits only."""
    body = field[1:] if field.startswith(b"-") else field
    if not body.isdigit():
        raise DataError(f"bad integer {field!r}")
    return int(field)


def parse_csv(data, name="<data>"):
    """Parse a whole candle file (bytes) into lists (open, high, low, close)."""
    opens, highs, lows, closes = [], [], [], []
    last_ts = None
    for lineno, line in enumerate(data.split(b"\n"), 1):
        if line.endswith(b"\r"):
            line = line[:-1]
        if not line:
            continue
        fields = line.split(b",")
        try:
            if len(fields) != 6:
                raise DataError(f"expected 6 fields, got {len(fields)}")
            if not fields[5]:
                raise DataError("empty volume")
            ts = parse_int(fields[0])
            if last_ts is not None and ts <= last_ts:
                raise DataError("timestamp not strictly increasing")
            last_ts = ts
            opens.append(parse_price(fields[1]))
            highs.append(parse_price(fields[2]))
            lows.append(parse_price(fields[3]))
            closes.append(parse_price(fields[4]))
        except DataError as err:
            raise DataError(f"{name}:{lineno}: {err}") from None
    return opens, highs, lows, closes


def load_dir(data_dir):
    """Load every `*.csv` file of `data_dir`, sorted by byte name: [(symbol, candles)]."""
    names = sorted(
        (e.name for e in os.scandir(data_dir) if e.is_file() and e.name.endswith(".csv")),
        key=os.fsencode,
    )
    result = []
    for name in names:
        with open(os.path.join(data_dir, name), "rb") as f:
            result.append((name[: -len(".csv")], parse_csv(f.read(), name)))
    return result
