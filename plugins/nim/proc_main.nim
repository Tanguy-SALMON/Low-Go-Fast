# stand-alone form of a plugin: one line of closes in, one value out; make.sh imports the plugin with --import
import std/[strutils, sequtils]
for line in stdin.lines:
  echo evaluate(line.splitWhitespace.map(parseFloat))
  stdout.flushFile
