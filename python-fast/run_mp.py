"""SOURCE CHANGED: same backtest modules, but `threads` > 1 means forked processes.

usage: PYTHONPATH=<dir holding backtest/> python3 run_mp.py <data_dir> <out_file> <processes> [step]
"""

import multiprocessing
import sys

import backtest.__main__ as cli
import backtest.simulate as sim

# mypyc: namedtuple records the import machinery as its module, so results would not pickle
sim.Result.__module__ = sim.__name__

_work = None  # inherited by the forked workers; a closure cannot be pickled


def _call(unit):
    return _work(unit)


class ForkPool:
    def __init__(self, max_workers):
        self.n = max_workers

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        pass

    def map(self, fn, units):
        global _work
        _work = fn
        with multiprocessing.get_context("fork").Pool(self.n) as pool:
            return pool.map(_call, units, chunksize=1)


if __name__ == "__main__":
    cli.ThreadPoolExecutor = ForkPool
    sys.exit(cli.main(sys.argv[1:]))
