## Exact number formatting (SPEC section 8.4): 6 decimals, correctly rounded
## from the binary value, ties to even; and the 16-digit hexadecimal form.

import std/[bitops, strutils]

const
  FractionBits = 52        ## Stored significand bits of a binary64.
  ExponentBias = 1075      ## Bias of the exponent of the integer significand.
  Million = 1_000_000'u64
  PowerOfFive = 15_625'u64 ## 10^6 = 15625 * 2^6

type
  Wide = object
    ## Unsigned 128-bit integer, just large enough for significand * 15625.
    hi, lo: uint64

func mulPowerOfFive(m: uint64): Wide =
  ## `m * 15625` without losing the bits above 64.
  let
    low = (m and 0xffff_ffff'u64) * PowerOfFive
    high = (m shr 32) * PowerOfFive + (low shr 32)
  Wide(hi: high shr 32, lo: (high shl 32) or (low and 0xffff_ffff'u64))

func shiftRight(x: Wide; count: int): uint64 =
  ## Low 64 bits of `x shr count`, for any `count >= 0`.
  if count == 0: x.lo
  elif count < 64: (x.hi shl (64 - count)) or (x.lo shr count)
  elif count < 128: x.hi shr (count - 64)
  else: 0

func trailingZeros(x: Wide): int =
  ## Number of zero bits below the lowest set bit; 128 for zero.
  if x.lo != 0: countTrailingZeroBits(x.lo)
  elif x.hi != 0: 64 + countTrailingZeroBits(x.hi)
  else: 128

func scaledFraction(m: uint64; bits: int): uint64 =
  ## `m / 2^bits * 10^6` rounded to an integer, half to even. Needs `bits >= 1`
  ## and `m < 2^bits`, so the result is at most 10^6.
  let
    product = mulPowerOfFive(m)
    drop = bits - 6 # 2^6 of the 10^6 cancels against the denominator
  if drop <= 0:
    return product.lo shl -drop
  let
    withHalf = product.shiftRight(drop - 1)         # last bit: worth one half
    isHalfOrMore = (withHalf and 1) == 1
    isAboveHalf = isHalfOrMore and product.trailingZeros < drop - 1
  result = withHalf shr 1
  if isAboveHalf or (isHalfOrMore and (result and 1) == 1):
    inc result

func formatFixed6*(x: float): string =
  ## Formats `x` with exactly 6 decimals; the sign follows the sign bit, so a
  ## small negative number gives `-0.000000`. Raises `ValueError` for NaN,
  ## infinities and magnitudes of 2^63 or more.
  if not (abs(x) < 9223372036854775808.0):
    raise newException(ValueError, "number out of range for 6 decimals: " & $x)
  let
    raw = cast[uint64](x)
    stored = raw and ((1'u64 shl FractionBits) - 1)
    biased = int((raw shr FractionBits) and 0x7ff)
    # |x| = significand * 2^exponent; subnormals have no implicit leading bit
    significand = if biased == 0: stored
                  else: stored or (1'u64 shl FractionBits)
    exponent = max(biased, 1) - ExponentBias
  var whole, fraction: uint64
  if exponent >= 0:
    whole = significand shl exponent
  else:
    let bits = -exponent
    if bits < 64:
      whole = significand shr bits
      fraction = scaledFraction(significand - (whole shl bits), bits)
    else:
      fraction = scaledFraction(significand, bits)
    if fraction == Million: # rounded up to the next integer
      inc whole
      fraction = 0
  if (raw shr 63) == 1:
    result.add '-'
  result.addInt whole
  result.add '.'
  result.add align($fraction, 6, '0')

func hex16*(x: uint64): string =
  ## 16 lowercase hexadecimal digits, zero-padded.
  toHex(x).toLowerAscii

func bitsHex*(x: float): string =
  ## The 64 bits of `x` in hexadecimal.
  hex16(cast[uint64](x))
