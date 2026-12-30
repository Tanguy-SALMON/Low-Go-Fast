# runs the Nim source given on standard input inside this process: the compiler, used as a library. Argument: the lib folder of Nim
import compiler/[nimeval, ast, llstream, lineinfos, options]
import std/[os, strutils]
let lib = paramStr(1)
proc run(src: string): float =
  let i = createInterpreter("plugin.nims", [lib, lib / "pure", lib / "core", lib / "std"])
  i.registerErrorHook proc (c: ConfigRef; info: TLineInfo; msg: string; sev: Severity) {.gcsafe.} =
    if sev == Error: raise newException(ValueError, msg)
  i.evalScript llStreamOpen(src)
  let arr = newNode(nkBracket)
  for c in [100.0, 102, 101, 105, 107, 106, 110, 109]: arr.add newFloatNode(nkFloatLit, c)
  i.callRoutine(i.selectRoutine("evaluate"), [arr]).getFloat
let src = stdin.readAll
try: echo "value ", run(src)
except CatchableError as e: echo "refused: ", e.msg
