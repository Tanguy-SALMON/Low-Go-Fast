## FNV-1a 64-bit hash (SPEC section 8.3).

const
  FnvOffset* = 0xcbf29ce484222325'u64 ## Hash of the empty input.
  FnvPrime = 0x100000001b3'u64

func addByte*(hash: var uint64; value: uint8) {.inline.} =
  ## Feeds one byte. Unsigned multiplication wraps modulo 2^64.
  hash = (hash xor uint64(value)) * FnvPrime

func addUint64*(hash: var uint64; value: uint64) {.inline.} =
  ## Feeds the 8 bytes of `value`, least significant first.
  for i in 0 ..< 8:
    hash.addByte(uint8((value shr (8 * i)) and 0xff))
