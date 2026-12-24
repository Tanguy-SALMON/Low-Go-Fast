# Package

version = "1.0.0"
author = "LangBench"
description = "LangBench strategy backtest (SPEC.md) in Nim"
license = "MIT"
srcDir = "src"
binDir = "build"
bin = @["langbench"]

# Dependencies

requires "nim >= 2.0.0"

# Tasks

task test, "Run every unit test":
  exec "nim c -r --nimcache:build/cache/test -o:build/test/tall tests/tall.nim"
