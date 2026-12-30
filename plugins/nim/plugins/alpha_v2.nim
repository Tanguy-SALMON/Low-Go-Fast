proc evaluate*(closes: openArray[float]): float {.exportc, dynlib, cdecl.} = closes[^1] - closes[0]
