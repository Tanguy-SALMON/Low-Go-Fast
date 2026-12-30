//// FNV-1a 64-bit hashing (SPEC section 8.3), wrapping at 2^64.

import gleam/int

/// FNV-1a 64 offset basis.
pub const offset = 0xcbf29ce484222325

const prime = 0x100000001b3

const mask = 0xffffffffffffffff

/// Feeds one byte.
pub fn byte(h: Int, x: Int) -> Int {
  int.bitwise_and(int.bitwise_exclusive_or(h, x) * prime, mask)
}

/// Feeds `v` as 8 bytes, little-endian.
pub fn u64_le(h: Int, v: Int) -> Int {
  u64_loop(h, v, 8)
}

fn u64_loop(h: Int, v: Int, left: Int) -> Int {
  case left {
    0 -> h
    _ ->
      u64_loop(
        byte(h, int.bitwise_and(v, 0xff)),
        int.bitwise_shift_right(v, 8),
        left - 1,
      )
  }
}

/// Feeds one trade: entry index, exit index, side byte (1 long, 2 short).
pub fn trade(h: Int, entry_index: Int, exit_index: Int, side_byte: Int) -> Int {
  h
  |> u64_le(entry_index)
  |> u64_le(exit_index)
  |> byte(side_byte)
}
