## Simulation of one setting on one symbol (SPEC section 5).

import candles, fnv, grid, indicators

const RoundTripCostBps = 10.0 ## 3 bps fee + 2 bps slippage, on two sides.

type
  Side = enum
    ## Direction of a position; the ordinal is the byte hashed for a trade.
    sideFlat = 0, sideLong = 1, sideShort = 2

  Position = object
    ## The open position, if `side` is not `sideFlat`.
    side: Side
    entryBar: int
    entry, stop, target: float

  Rules = object
    ## The thresholds of a setting, converted to floats once.
    slopeMin, rsiCeiling, rsiFloor, stopAtr, targetAtr: float
    hold, warmUp: int

  Scratch* = object
    ## Indicator arrays, allocated once per worker and overwritten by each unit.
    emaFast, emaSlow, atr, rsi, slope, highest, lowest: seq[float]

  UnitResult* = object
    ## Outcome of one unit.
    trades*, wins*: int
    net*: float   ## Sum of the net results of the trades, bps.
    hash*: uint64 ## FNV-1a over the trades.

func initScratch*(bars: int): Scratch =
  ## Buffers for series of at most `bars` candles.
  Scratch(emaFast: newSeq[float](bars), emaSlow: newSeq[float](bars),
    atr: newSeq[float](bars), rsi: newSeq[float](bars),
    slope: newSeq[float](bars), highest: newSeq[float](bars),
    lowest: newSeq[float](bars))

func computeIndicators(scratch: var Scratch; series: Series;
    setting: Setting) =
  ## Recomputes every indicator of the setting from the candles.
  scratch.emaFast.ema(series.close, setting.fast)
  scratch.emaSlow.ema(series.close, setting.slow)
  scratch.atr.atr(series.high, series.low, series.close)
  scratch.rsi.rsi(series.close, setting.rsiN)
  scratch.slope.slope(series.close, setting.slopeLen)
  channel(scratch.highest, scratch.lowest, series.high, series.low, setting.brk)

func initRules(setting: Setting): Rules =
  ## Converts the integer parameters of a setting.
  Rules(slopeMin: float(setting.slopeMinC) / 100.0,
    rsiCeiling: float(setting.rsiHi), rsiFloor: float(100 - setting.rsiHi),
    stopAtr: float(setting.kstopT) / 10.0,
    targetAtr: float(setting.ktgtT) / 10.0, hold: setting.hold,
    warmUp: max([setting.slow - 1, setting.fast - 1, AtrPeriod, setting.rsiN,
      setting.slopeLen - 1, setting.brk]))

func findExit(position: Position; series: Series; t, hold: int;
    price: var float): bool {.inline.} =
  ## Whether the open position closes on bar `t`, and at which `price`. The stop
  ## comes before the target: a bar that touches both exits at the stop.
  let open = series.open[t]
  result = true
  if position.side == sideLong:
    if open <= position.stop: price = open
    elif series.low[t] <= position.stop: price = position.stop
    elif open >= position.target: price = open
    elif series.high[t] >= position.target: price = position.target
    else: result = false
  else:
    if open >= position.stop: price = open
    elif series.high[t] >= position.stop: price = position.stop
    elif open <= position.target: price = open
    elif series.low[t] <= position.target: price = position.target
    else: result = false
  if not result and
      (t - position.entryBar + 1 >= hold or t == series.len - 1):
    price = series.close[t]
    result = true

func book(unit: var UnitResult; position: Position; exitBar: int;
    price: float) {.inline.} =
  ## Adds a closed trade to the totals and to the hash.
  let diff = if position.side == sideLong: price - position.entry
             else: position.entry - price
  let ratio = diff / position.entry
  let gross = ratio * 10000.0
  let net = gross - RoundTripCostBps
  inc unit.trades
  if net > 0.0: inc unit.wins
  unit.net = unit.net + net
  unit.hash.addUint64(uint64(position.entryBar))
  unit.hash.addUint64(uint64(exitBar))
  unit.hash.addByte(uint8(ord(position.side)))

func signalAt(scratch: Scratch; rules: Rules; close: float;
    t: int): Side {.inline.} =
  ## Direction to enter after the close of bar `t`; uses bars up to `t` only.
  let
    fast = scratch.emaFast[t]
    slow = scratch.emaSlow[t]
  if fast > slow and scratch.slope[t] > rules.slopeMin and
      scratch.rsi[t] < rules.rsiCeiling and close > scratch.highest[t]:
    sideLong
  elif fast < slow and scratch.slope[t] < -rules.slopeMin and
      scratch.rsi[t] > rules.rsiFloor and close < scratch.lowest[t]:
    sideShort
  else:
    sideFlat

func openPosition(side: Side; entryBar: int; entry, atr: float;
    rules: Rules): Position {.inline.} =
  ## Position filled at `entry`, with its stop and target set from the ATR.
  let
    stopDistance = rules.stopAtr * atr
    targetDistance = rules.targetAtr * atr
  result = Position(side: side, entryBar: entryBar, entry: entry)
  if side == sideLong:
    result.stop = entry - stopDistance
    result.target = entry + targetDistance
  else:
    result.stop = entry + stopDistance
    result.target = entry - targetDistance

func runUnit*(series: Series; setting: Setting;
    scratch: var Scratch): UnitResult =
  ## Runs one setting on one symbol: computes the indicators, then walks the
  ## bars. A signal on the close of a bar fills at the open of the next one.
  scratch.computeIndicators(series, setting)
  let
    rules = initRules(setting)
    last = series.len - 1
  var position = Position(side: sideFlat)
  result = UnitResult(hash: FnvOffset)
  for t in 0 .. last:
    # 1. Manage the open position on this bar.
    if position.side != sideFlat:
      var price: float
      if position.findExit(series, t, rules.hold, price):
        result.book(position, t, price)
        position.side = sideFlat
    # 2. Look for a signal on the close of this bar.
    if position.side == sideFlat and t >= rules.warmUp and t < last and
        scratch.atr[t] > 0.0:
      let side = scratch.signalAt(rules, series.close[t], t)
      if side != sideFlat:
        position = openPosition(side, t + 1, series.open[t + 1],
          scratch.atr[t], rules)
