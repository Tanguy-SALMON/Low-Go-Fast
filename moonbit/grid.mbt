///|
/// One strategy setting of the grid (SPEC section 6).
#derive(Debug, Eq)
pub(all) struct Setting {
  sid : Int32
  fast : Int32
  slow : Int32
  slope_len : Int32
  slope_min_c : Int32
  brk : Int32
  rsi_n : Int32
  rsi_hi : Int32
  kstop_t : Int32
  ktgt_t : Int32
  hold : Int32
}

///|
/// Number of settings in the full grid.
pub const GRID_SIZE : Int32 = 2304

///|
/// Field copy, so that a worker thread owns every object it touches.
pub fn Setting::copy(self : Setting) -> Setting {
  { ..self, }
}

///|
/// The 2,304 settings in generation order (first field outermost).
pub fn build_grid() -> Array[Setting] {
  let grid : Array[Setting] = []
  for fast in [5, 10, 20] {
    for slow in [50, 100, 200] {
      for slope_len in [20, 40] {
        for slope_min_c in [10, 40] {
          for brk in [20, 40] {
            for rsi_n in [9, 14] {
              for rsi_hi in [70, 80] {
                for kstop_t in [15, 25] {
                  for ktgt_t in [20, 40] {
                    for hold in [60, 240] {
                      grid.push({
                        sid: grid.length(),
                        fast,
                        slow,
                        slope_len,
                        slope_min_c,
                        brk,
                        rsi_n,
                        rsi_hi,
                        kstop_t,
                        ktgt_t,
                        hold,
                      })
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
  }
  grid
}
