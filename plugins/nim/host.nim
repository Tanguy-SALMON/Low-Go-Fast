# Plugin host in Nim: std/dynlib, runtime shared through libnimrtl. Contract and modes: ../SPEC.md
import std/[algorithm, dynlib, monotimes, os, osproc, posix, sequtils, streams, strutils, tables, times]

type
  Evaluate = proc (closes: openArray[float]): float {.cdecl.} # in C: double (*)(const double *, int64_t)
  Stamp = tuple[ino: Ino, size: Off, sec: int64, nsec: int]
  Plugin = object
    stamp: Stamp
    lib: LibHandle
    evaluate: Evaluate # nil: not loaded, or stopped after an error
const Ext = ".dylib"
var closes = [100.0, 102, 101, 105, 107, 106, 110, 109]

proc dlerror(): cstring {.importc, header: "<dlfcn.h>".} # std/dynlib does not give the reason
proc say(s: string) = (echo s; stdout.flushFile)
proc oneLine(s: string): string = s.splitWhitespace.join(" ")
proc show(v: float): string = formatFloat(v, ffDefault, 10).strip(leading = false, chars = {'0'}).strip(leading = false, chars = {'.'})

proc load(path: string): (LibHandle, Evaluate) =
  let lib = loadLib(path)
  if lib == nil: raise newException(LibraryError, $dlerror())
  try: (lib, cast[Evaluate](lib.checkedSymAddr("evaluate")))
  except LibraryError: (unloadLib lib; raise)

proc unload(lib: LibHandle) =
  let destroyGlobals = cast[proc () {.cdecl.}](lib.symAddr("NimDestroyGlobals")) # a Nim library never does it by itself
  if destroyGlobals != nil: destroyGlobals()
  unloadLib lib

proc files(dir: string): seq[string] =
  for kind, path in walkDir(dir):
    if path.endsWith(Ext) and not path.lastPathPart.startsWith('.'): result.add path
  sort result

proc watch(dir: string) =
  var all: OrderedTable[string, Plugin]
  var last = "?"
  var first = true
  while true:
    let paths = files(dir)
    for path in paths:
      let name = path.splitFile.name
      var st: Stat
      if stat(path.cstring, st) != 0: continue
      let stamp: Stamp = (st.st_ino, st.st_size, st.st_mtim.tv_sec.int64, st.st_mtim.tv_nsec.int)
      if name in all:
        if all[name].stamp == stamp: continue
        if all[name].lib != nil: unload all[name].lib
      var p = Plugin(stamp: stamp)
      try:
        (p.lib, p.evaluate) = load(path)
        say "load " & name
      except LibraryError as e: say "loadfail " & name & " " & e.msg.oneLine
      all[name] = p
    for name in all.keys.toSeq:
      if dir / name & Ext notin paths:
        if all[name].lib != nil: unload all[name].lib
        all.del name
        say "unload " & name
    all.sort(proc (a, b: (string, Plugin)): int = cmp(a[0], b[0]))
    var line = "tick"
    for name, p in all.mpairs:
      if p.evaluate == nil: continue
      try: line.add " " & name & "=" & p.evaluate(closes).show
      except Exception as e: # Defect too: an index out of bounds is one
        p.evaluate = nil
        say "error " & name & " " & $e.name & ": " & e.msg.oneLine
    if line != last: say line
    last = line
    if first: say "ready"
    first = false
    sleep 50

proc mark(label: string) = (say "mark " & label; discard stdin.readLine)
proc once(path: string): float =
  let (lib, evaluate) = load(path)
  result = evaluate(closes)
  unload lib

proc now(): float = getMonoTime().ticks.float # ns
proc firstStatic(c: openArray[float]): float {.cdecl, noinline.} =
  {.emit: "__asm__ volatile(\"\");".}
  c[0]
var sink: float
template nsPerCall(call: untyped): float = # a template, so that one loop is a direct call and the other goes through the pointer
  var best = Inf
  for _ in 1..5:
    var n = 0
    let t0 = now()
    while now() - t0 < 1e8:
      for i in 0 ..< 1_000_000: (closes[0] = i.float; sink += call(closes))
      n += 1_000_000
    best = min(best, (now() - t0) / n.float)
  best
proc bench(dir, firstPlugin: string) =
  var times: seq[float]
  for path in files(dir):
    let t0 = now()
    let (lib, evaluate) = load(path)
    sink += evaluate(closes)
    times.add now() - t0
    unload lib
  say "load_us " & $(sorted(times)[times.len div 2] / 1000)
  let (_, evaluate) = load(firstPlugin)
  say "static_ns " & $nsPerCall(firstStatic)
  say "call_ns " & $nsPerCall(evaluate)

proc ask(p: Process): float =
  p.inputStream.writeLine closes.join(" ")
  p.inputStream.flush
  p.outputStream.readLine.parseFloat # EOFError or IOError when the child is gone
proc fallback(good, bad: string) =
  let g = startProcess(good, options = {})
  say "value " & g.ask.show
  var times: seq[float]
  for _ in 1..2000:
    let t0 = now()
    discard g.ask
    times.add now() - t0
  say "proc_us " & $(sorted(times)[1000] / 1000)
  let b = startProcess(bad, options = {})
  try: say "bad program answered " & $b.ask
  except IOError, OSError:
    let code = b.waitForExit # osproc: 128 + signal
    say "survived child ended by " & (if code > 128: "signal " & $(code - 128) else: "status " & $code)
  say "value " & g.ask.show
  terminate g

let args = commandLineParams()
if args.len < 2: quit 2
var sum = 0.0
case args[0]
of "watch": watch(args[1])
of "cycles":
  let fleet = files(args[1])
  for _ in 1..10: sum += once(fleet[0])
  mark "warm"
  for path in fleet: sum += once(path)
  mark "c100"
  for _ in 1..9:
    for path in fleet: sum += once(path)
  mark "c1000"
  say "sum " & $sum
of "many":
  let fleet = files(args[1])
  mark "empty"
  for path in fleet: sum += load(path)[1](closes)
  mark "loaded"
  say "sum " & $sum
of "bench": bench(args[1], args[2])
of "proc": fallback(args[1], args[2])
else: quit 2
