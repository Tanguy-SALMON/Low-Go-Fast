def evaluate(closes: list[float]) -> float:
    return closes[len(closes)]  # IndexError
