proc evaluate*(closes: openArray[float]): float {.exportc, dynlib, cdecl.} = closes[0]
