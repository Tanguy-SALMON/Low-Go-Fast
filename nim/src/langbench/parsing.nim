## Strict decimal parsing (SPEC section 3). The standard library parsers are not
## used: they accept other notations (`1_000`, `1e5`), and the SPEC defines the
## exact arithmetic for prices.

const
  MaxDigits = 15    ## Any integer of 15 digits is exact in a binary64.
  MaxIntDigits = 18 ## Always fits in an int64.
  PowersOfTen = [1.0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11,
    1e12, 1e13, 1e14, 1e15]

func quoted(text: openArray[char]): string =
  ## `text` between quotes, for error messages.
  result.add '"'
  for c in text:
    result.add c
  result.add '"'

func parseInteger*(text: openArray[char]): int =
  ## Parses `[-]digits`. Raises `ValueError` on anything else.
  let first = if text.len > 0 and text[0] == '-': 1 else: 0
  if text.len == first or text.len - first > MaxIntDigits:
    raise newException(ValueError, "invalid integer " & quoted(text))
  for i in first ..< text.len:
    if text[i] notin {'0' .. '9'}:
      raise newException(ValueError, "invalid integer " & quoted(text))
    result = result * 10 + (ord(text[i]) - ord('0'))
  if first == 1:
    result = -result

func parsePrice*(text: openArray[char]): float =
  ## Parses `[-]digits[.digits]` with at most 15 significant digits. The digits
  ## form an exact integer, divided once by an exact power of ten, so the result
  ## is the correctly rounded value. Raises `ValueError` on anything else.
  var
    mantissa = 0
    significant = 0 # digits after the leading zeros
    wholeDigits = 0
    decimals = 0
    seenDot = false
  let negative = text.len > 0 and text[0] == '-'
  for i in ord(negative) ..< text.len:
    let c = text[i]
    case c
    of '0' .. '9':
      mantissa = mantissa * 10 + (ord(c) - ord('0'))
      if mantissa > 0: inc significant
      if seenDot: inc decimals
      else: inc wholeDigits
      if significant > MaxDigits or decimals > MaxDigits:
        raise newException(ValueError, "too many digits in " & quoted(text))
    of '.':
      if seenDot:
        raise newException(ValueError, "invalid number " & quoted(text))
      seenDot = true
    else:
      raise newException(ValueError, "invalid number " & quoted(text))
  if wholeDigits == 0 or (seenDot and decimals == 0):
    raise newException(ValueError, "invalid number " & quoted(text))
  result = float(mantissa)
  if decimals > 0:
    result = result / PowersOfTen[decimals]
  if negative:
    result = -result
