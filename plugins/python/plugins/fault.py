import ctypes


def evaluate(closes: list[float]) -> float:
    ctypes.c_double.from_address(0).value = closes[-1]
    return 0.0
