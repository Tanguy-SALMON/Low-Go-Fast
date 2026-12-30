def evaluate(closes: list[float]) -> float:
    return closes[-1] - closes[0]
