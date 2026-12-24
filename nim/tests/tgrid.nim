## Grid generation (SPEC section 6).

{.used.} # imported by tall.nim only for its tests

import std/unittest
import langbench/grid

suite "grid":
  let grid = buildGrid()

  test "has 2304 settings numbered in order":
    check grid.len == 2304
    for i, setting in grid:
      check setting.sid == i

  test "varies the last field fastest":
    check grid[0] == Setting(sid: 0, fast: 5, slow: 50, slopeLen: 20,
      slopeMinC: 10, brk: 20, rsiN: 9, rsiHi: 70, kstopT: 15, ktgtT: 20,
      hold: 60)
    check grid[1].hold == 240
    check grid[2].ktgtT == 40
    check grid[^1] == Setting(sid: 2303, fast: 20, slow: 200, slopeLen: 40,
      slopeMinC: 40, brk: 40, rsiN: 14, rsiHi: 80, kstopT: 25, ktgtT: 40,
      hold: 240)

  test "keeps one setting out of step":
    let kept = grid.everyNth(16)
    check kept.len == 144
    check kept[1].sid == 16
    check kept[^1].sid == 2288
