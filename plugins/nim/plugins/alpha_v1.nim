proc evaluate*(closes: openArray[float]): float {.exportc, dynlib, cdecl.} =
  for close in closes: result += close
  result /= closes.len.float
