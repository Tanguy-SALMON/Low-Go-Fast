//// The parameter grid (SPEC section 6).

import gleam/int
import gleam/list

/// One setting of the grid, with its setting id.
pub type Setting {
  Setting(
    sid: Int,
    fast: Int,
    slow: Int,
    slope_len: Int,
    slope_min_c: Int,
    brk: Int,
    rsi_n: Int,
    rsi_hi: Int,
    kstop_t: Int,
    ktgt_t: Int,
    hold: Int,
  )
}

/// Size of the full grid.
pub const size = 2304

/// The settings with `sid % step == 0`, in increasing sid.
pub fn settings(step: Int) -> List(Setting) {
  int.range(from: 0, to: size, with: [], run: fn(acc, sid) {
    case sid % step {
      0 -> [setting(sid), ..acc]
      _ -> acc
    }
  })
  |> list.reverse
}

/// Decodes `sid` as a mixed-radix number whose last digit is the innermost
/// loop (`hold`): the same order as the nested generation loops.
pub fn setting(sid: Int) -> Setting {
  let #(hold, r) = digit(sid, [60, 240])
  let #(ktgt_t, r) = digit(r, [20, 40])
  let #(kstop_t, r) = digit(r, [15, 25])
  let #(rsi_hi, r) = digit(r, [70, 80])
  let #(rsi_n, r) = digit(r, [9, 14])
  let #(brk, r) = digit(r, [20, 40])
  let #(slope_min_c, r) = digit(r, [10, 40])
  let #(slope_len, r) = digit(r, [20, 40])
  let #(slow, r) = digit(r, [50, 100, 200])
  let #(fast, _) = digit(r, [5, 10, 20])
  Setting(
    sid:,
    fast:,
    slow:,
    slope_len:,
    slope_min_c:,
    brk:,
    rsi_n:,
    rsi_hi:,
    kstop_t:,
    ktgt_t:,
    hold:,
  )
}

/// Picks `values[r % len]` and returns it with `r / len`.
fn digit(r: Int, values: List(Int)) -> #(Int, Int) {
  let n = list.length(values)
  let assert [v, ..] = list.drop(values, r % n)
  #(v, r / n)
}
