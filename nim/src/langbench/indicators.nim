## Technical indicators (SPEC section 4).
##
## Each function fills `dest`, which is at least as long as its inputs. Entries
## before the first valid index are left untouched and must not be read; a series
## too short for the period leaves `dest` untouched.
##
## Every statement holds one rounded floating-point operation, in the order given
## by the SPEC: do not merge or reorder them, the last bits would change.

const AtrPeriod* = 14 ## Fixed ATR period.

func ema*(dest: var openArray[float]; closes: openArray[float]; n: int) =
  ## Exponential moving average seeded by the mean of the first `n` closes.
  ## Valid from `n - 1`.
  if closes.len < n: return
  var sum = 0.0
  for i in 0 ..< n:
    sum = sum + closes[i]
  var value = sum / float(n)
  dest[n - 1] = value
  let alpha = 2.0 / float(n + 1)
  for i in n ..< closes.len:
    let diff = closes[i] - value
    let move = alpha * diff
    value = value + move
    dest[i] = value

func trueRange(high, low, previousClose: float): float {.inline.} =
  ## Largest of the bar range and its two distances to the previous close.
  let
    range = high - low
    up = abs(high - previousClose)
    down = abs(low - previousClose)
  result = range
  if up > result: result = up
  if down > result: result = down

func atr*(dest: var openArray[float]; highs, lows, closes: openArray[float]) =
  ## Wilder average true range over `AtrPeriod` bars. Valid from `AtrPeriod`.
  if closes.len <= AtrPeriod: return
  var sum = 0.0
  for i in 1 .. AtrPeriod:
    sum = sum + trueRange(highs[i], lows[i], closes[i - 1])
  var value = sum / float(AtrPeriod)
  dest[AtrPeriod] = value
  for i in AtrPeriod + 1 ..< closes.len:
    let weighted = value * float(AtrPeriod - 1)
    let total = weighted + trueRange(highs[i], lows[i], closes[i - 1])
    value = total / float(AtrPeriod)
    dest[i] = value

func rsiValue(averageGain, averageLoss: float): float {.inline.} =
  ## RSI of the two averages; 50 when nothing moved, 100 without any loss.
  if averageLoss == 0.0:
    return if averageGain == 0.0: 50.0 else: 100.0
  let strength = averageGain / averageLoss
  let divisor = 1.0 + strength
  let share = 100.0 / divisor
  100.0 - share

func rsi*(dest: var openArray[float]; closes: openArray[float]; n: int) =
  ## Wilder relative strength index. Valid from `n`.
  if closes.len <= n: return
  var gains, losses = 0.0
  for i in 1 .. n:
    let change = closes[i] - closes[i - 1]
    gains = gains + (if change > 0.0: change else: 0.0)
    losses = losses + (if change < 0.0: -change else: 0.0)
  let
    period = float(n)
    previousWeight = float(n - 1)
  var
    averageGain = gains / period
    averageLoss = losses / period
  dest[n] = rsiValue(averageGain, averageLoss)
  for i in n + 1 ..< closes.len:
    let change = closes[i] - closes[i - 1]
    let weightedGain = averageGain * previousWeight
    let totalGain = weightedGain + (if change > 0.0: change else: 0.0)
    averageGain = totalGain / period
    let weightedLoss = averageLoss * previousWeight
    let totalLoss = weightedLoss + (if change < 0.0: -change else: 0.0)
    averageLoss = totalLoss / period
    dest[i] = rsiValue(averageGain, averageLoss)

func slopeWeights*(length: int): seq[float] =
  ## Centred bar positions `j - (length - 1) / 2`.
  let half = float(length - 1) / 2.0
  result = newSeq[float](length)
  for j in 0 ..< length:
    result[j] = float(j) - half

func slope*(dest: var openArray[float]; closes: openArray[float];
    length: int) =
  ## Linear-regression slope of the last `length` closes, in bps of the close
  ## per bar. Computed directly, O(length) per bar. Valid from `length - 1`.
  let
    weights = slopeWeights(length)
    sxx = float(length * (length * length - 1)) / 12.0
  for i in length - 1 ..< closes.len:
    let base = i - length + 1
    var acc = 0.0
    for j in 0 ..< length:
      let product = weights[j] * closes[base + j]
      acc = acc + product
    let perBar = acc / sxx
    let relative = perBar / closes[i]
    dest[i] = relative * 10000.0

func channel*(highest, lowest: var openArray[float];
    highs, lows: openArray[float]; lookback: int) =
  ## Highest high and lowest low of the `lookback` bars before bar `i`, which is
  ## excluded. Scanned directly, O(lookback) per bar. Valid from `lookback`.
  for i in lookback ..< highs.len:
    var
      top = highs[i - lookback]
      bottom = lows[i - lookback]
    for j in i - lookback + 1 ..< i:
      if highs[j] > top: top = highs[j]
      if lows[j] < bottom: bottom = lows[j]
    highest[i] = top
    lowest[i] = bottom
