## Loading of the candle files (SPEC section 3).

import std/[algorithm, os, strutils]
import parsing

type
  Series* = object
    ## The candles of one symbol, one array per field, in file order.
    symbol*: string
    time*: seq[int] ## Unix seconds, strictly increasing.
    open*, high*, low*, close*: seq[float]

  CandleError* = object of CatchableError
    ## A candle file breaks the format; candles are never repaired.

const FieldCount = 6 # ts,open,high,low,close,volume

func len*(series: Series): int =
  ## Number of candles.
  series.close.len

func addCandle(series: var Series; line: openArray[char]) =
  ## Parses one line and appends its candle. Raises `ValueError` if malformed.
  var
    bounds: array[FieldCount + 1, int] # field f is bounds[f] ..< bounds[f+1]-1
    fields = 1
  for i, c in line:
    if c == ',':
      if fields == FieldCount:
        raise newException(ValueError, "more than 6 fields")
      bounds[fields] = i + 1
      inc fields
  if fields != FieldCount:
    raise newException(ValueError, "expected 6 fields, got " & $fields)
  bounds[FieldCount] = line.len + 1

  template field(f: int): untyped =
    line.toOpenArray(bounds[f], bounds[f + 1] - 2)

  let time = parseInteger(field(0))
  if series.time.len > 0 and time <= series.time[^1]:
    raise newException(ValueError, "timestamp is not increasing: " & $time)
  if field(5).len == 0:
    raise newException(ValueError, "empty volume")
  series.time.add time
  series.open.add parsePrice(field(1))
  series.high.add parsePrice(field(2))
  series.low.add parsePrice(field(3))
  series.close.add parsePrice(field(4))

func parseCandles*(symbol, text: string): Series =
  ## Parses the whole content of a candle file. Empty lines are skipped and a
  ## carriage return before the line feed is dropped. Raises `CandleError` with
  ## the line number on the first malformed line.
  result = Series(symbol: symbol)
  var
    start = 0
    lineNumber = 0
  while start < text.len:
    inc lineNumber
    var stop = text.find('\n', start)
    if stop < 0: stop = text.len
    let next = stop + 1
    if stop > start and text[stop - 1] == '\r': dec stop
    if stop > start:
      try:
        result.addCandle(text.toOpenArray(start, stop - 1))
      except ValueError as e:
        raise newException(CandleError,
          symbol & ".csv line " & $lineNumber & ": " & e.msg, e)
    start = next

proc loadCandles*(dataDir: string): seq[Series] =
  ## Loads every regular `.csv` file of `dataDir`, sorted by file name in byte
  ## order. Raises `OSError`, `IOError` or `CandleError`.
  var names: seq[string]
  for kind, name in walkDir(dataDir, relative = true, checkDir = true):
    if kind == pcFile and name.endsWith(".csv"):
      names.add name
  names.sort()
  if names.len == 0:
    raise newException(CandleError, "no .csv file in " & dataDir)
  for name in names:
    result.add parseCandles(name[0 ..< name.len - ".csv".len],
      readFile(dataDir / name))
