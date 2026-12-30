import std/volatile
proc evaluate*(closes: openArray[float]): float {.exportc, dynlib, cdecl.} =
  volatileStore(cast[ptr float](0), closes[^1])
