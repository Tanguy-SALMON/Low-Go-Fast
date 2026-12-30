"""CLI: python3 -m backtest <data_dir> <out_file> <threads> [step]  (SPEC section 1)."""

import sys
import time
from concurrent.futures import ThreadPoolExecutor

from backtest.candles import DataError, load_dir
from backtest.output import HEADER, f64_bits, format_bps, result_line
from backtest.simulate import FNV_OFFSET, fnv_bytes, grid, run_unit

USAGE = "usage: python3 -m backtest <data_dir> <out_file> <threads> [step]"
BUILD = "none"  # no build step: the none and light builds are the same command


def parse_args(argv):
    """Return (data_dir, out_file, threads, step) or None on any usage error."""
    if len(argv) not in (3, 4):
        return None
    try:
        threads = int(argv[2])
        step = int(argv[3]) if len(argv) == 4 else 1
    except ValueError:
        return None
    if threads < 1 or step < 1:
        return None
    return argv[0], argv[1], threads, step


def main(argv):
    """Run the backtest; return the process exit code."""
    args = parse_args(argv)
    if args is None:
        print(USAGE, file=sys.stderr)
        return 2
    data_dir, out_file, threads, step = args

    t0 = time.perf_counter()
    try:
        symbols = load_dir(data_dir)
    except (OSError, DataError) as err:
        print(f"error: {err}", file=sys.stderr)
        return 1
    t1 = time.perf_counter()

    settings = grid()
    units = [
        (sid, k)
        for sid in range(0, len(settings), step)
        for k in range(len(symbols))
    ]

    def work(unit):
        sid, k = unit
        return run_unit(symbols[k][1], settings[sid])

    t2 = time.perf_counter()
    if threads == 1:
        results = [work(u) for u in units]
    else:
        with ThreadPoolExecutor(max_workers=threads) as pool:
            results = list(pool.map(work, units))
    t3 = time.perf_counter()

    lines = [HEADER]
    lines += [
        result_line(sid, symbols[k][0], settings[sid], res)
        for (sid, k), res in zip(units, results)
    ]
    try:
        with open(out_file, "w", encoding="ascii", newline="\n") as f:
            f.writelines(lines)
    except OSError as err:
        print(f"error: {err}", file=sys.stderr)
        return 1
    t4 = time.perf_counter()

    total = 0.0
    h = FNV_OFFSET
    for res in results:
        total = total + res.net
        h = fnv_bytes(h, res.hash.to_bytes(8, "little"))
    bars = sum(len(c[3]) for _, c in symbols)
    print(f"lang=python build={BUILD} threads={threads}")
    print(f"symbols={len(symbols)} bars={bars} settings={len(settings)} units={len(units)}")
    print(
        f"trades={sum(r.trades for r in results)} wins={sum(r.wins for r in results)}"
        f" net_bps={format_bps(total)} net_bits={f64_bits(total)} hash={h:016x}"
    )
    print(f"load_s={t1 - t0:.3f} compute_s={t3 - t2:.3f} write_s={t4 - t3:.3f}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
