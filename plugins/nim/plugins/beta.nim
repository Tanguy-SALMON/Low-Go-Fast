proc evaluate*(closes: openArray[float]): float {.exportc, dynlib, cdecl.} = max(closes)
