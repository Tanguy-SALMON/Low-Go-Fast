# reads one past the end: IndexDefect
proc evaluate*(closes: openArray[float]): float {.exportc, dynlib, cdecl.} = closes[closes.len]
