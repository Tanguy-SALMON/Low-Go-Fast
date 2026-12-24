## LangBench strategy backtest, see `SPEC.md`.
##
## Usage: `langbench <data_dir> <out_file> <threads> [step]`

import std/[monotimes, os, strutils, times]
import langbench/[candles, grid, parsing, report, runner]

const
  Usage = """
Usage: langbench <data_dir> <out_file> <threads> [step]
  threads  integer >= 1
  step     integer >= 1 (default 1): run the settings with sid % step == 0"""
  BuildLabel = when defined(release): "light" else: "none"

type
  Options = object
    ## The command line.
    dataDir, outFile: string
    threads, step: Positive

proc parseCount(name, text: string): Positive =
  ## Parses an argument that must be an integer >= 1, or raises `ValueError`.
  let value = parseInteger(text)
  if value < 1:
    raise newException(ValueError, name & " must be >= 1, got " & text)
  value

proc parseOptions(args: seq[string]): Options =
  ## Reads the command line. Raises `ValueError` when it is invalid.
  if args.len notin 3 .. 4:
    raise newException(ValueError, "expected 3 or 4 arguments, got " &
      $args.len)
  Options(dataDir: args[0], outFile: args[1],
    threads: parseCount("threads", args[2]),
    step: if args.len == 4: parseCount("step", args[3]) else: 1)

proc secondsSince(start: MonoTime): string =
  ## Elapsed time in seconds with 3 decimals.
  let elapsed = (getMonoTime() - start).inMicroseconds
  formatFloat(float(elapsed) / 1e6, ffDecimal, 3)

proc run(options: Options) =
  ## Loads the candles, runs the units, writes the results, prints the summary.
  let grid = buildGrid()
  let settings = grid.everyNth(options.step)

  let loadStart = getMonoTime()
  let series = loadCandles(options.dataDir)
  let loadTime = secondsSince(loadStart)

  let computeStart = getMonoTime()
  let units = runUnits(series, settings, options.threads)
  let computeTime = secondsSince(computeStart)

  let writeStart = getMonoTime()
  writeFile(options.outFile, formatResults(series, settings, units))
  let writeTime = secondsSince(writeStart)

  var bars = 0
  for s in series:
    bars += s.len
  echo "lang=nim build=", BuildLabel, " threads=", options.threads
  echo "symbols=", series.len, " bars=", bars, " settings=", grid.len,
    " units=", units.len
  echo summaryLine(units)
  echo "load_s=", loadTime, " compute_s=", computeTime, " write_s=", writeTime

proc main() =
  ## Exit codes: 0 success, 1 failure while running, 2 invalid command line.
  let options =
    try:
      parseOptions(commandLineParams())
    except ValueError as e:
      stderr.writeLine "langbench: ", e.msg
      stderr.writeLine Usage
      quit 2
  try:
    run(options)
  except CatchableError as e:
    stderr.writeLine "langbench: ", e.msg
    quit 1

when isMainModule:
  main()
