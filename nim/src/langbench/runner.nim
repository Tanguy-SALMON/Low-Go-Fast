## Runs every unit, on the main thread or on worker threads (SPEC section 7).

import std/atomics
import candles, grid, simulation

type
  Job = object
    ## What the workers share. Everything is read-only while they run, except the
    ## unit counter (atomic) and the result slots (one writer each).
    series: seq[Series]
    settings: seq[Setting]
    results: seq[UnitResult]
    maxBars: int
    nextUnit: Atomic[int]

proc runOne(job: ptr Job; unit: int; scratch: var Scratch) =
  ## Computes one unit into its own slot. Units go setting by setting, and
  ## symbol by symbol inside a setting.
  let symbols = job.series.len
  job.results[unit] = runUnit(job.series[unit mod symbols],
    job.settings[unit div symbols], scratch)

proc work(job: ptr Job) {.thread.} =
  ## Worker thread: takes the next free unit until none is left.
  var scratch = initScratch(job.maxBars)
  while true:
    let unit = job.nextUnit.fetchAdd(1)
    if unit >= job.results.len: break
    job.runOne(unit, scratch)

proc runUnits*(series: seq[Series]; settings: seq[Setting];
    threads: Positive): seq[UnitResult] =
  ## Results of all the units (setting x symbol) in unit order. With one thread
  ## no thread is created. The results do not depend on `threads`.
  var job = Job(series: series, settings: settings,
    results: newSeq[UnitResult](series.len * settings.len))
  for s in series:
    job.maxBars = max(job.maxBars, s.len)
  if threads == 1:
    var scratch = initScratch(job.maxBars)
    for unit in 0 ..< job.results.len:
      runOne(addr job, unit, scratch)
  else:
    # `job` outlives the workers: they are joined before it leaves scope.
    var workers = newSeq[Thread[ptr Job]](threads)
    for worker in workers.mitems:
      createThread(worker, work, addr job)
    joinThreads(workers)
  result = move job.results
