//! The grid of settings (SPEC section 6).

/// Number of settings of the full grid.
pub const GRID_SIZE: usize = 2304;

/// One setting of the strategy.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Setting {
    /// Position in generation order.
    pub sid: usize,
    /// EMA fast period.
    pub fast: u32,
    /// EMA slow period.
    pub slow: u32,
    /// Regression window.
    pub slope_len: u32,
    /// Minimum slope, in hundredths of a bps per bar.
    pub slope_min_c: u32,
    /// Breakout lookback.
    pub brk: u32,
    /// RSI period.
    pub rsi_n: u32,
    /// RSI ceiling for longs; the floor for shorts is `100 - rsi_hi`.
    pub rsi_hi: u32,
    /// Stop distance, in tenths of ATR.
    pub kstop_t: u32,
    /// Target distance, in tenths of ATR.
    pub ktgt_t: u32,
    /// Time exit, in bars held.
    pub hold: u32,
}

/// The values of each field, first list outermost.
const AXES: [&[u32]; 10] = [
    &[5, 10, 20],    // fast
    &[50, 100, 200], // slow
    &[20, 40],       // slope_len
    &[10, 40],       // slope_min_c
    &[20, 40],       // brk
    &[9, 14],        // rsi_n
    &[70, 80],       // rsi_hi
    &[15, 25],       // kstop_t
    &[20, 40],       // ktgt_t
    &[60, 240],      // hold
];

/// The setting number `sid`: its mixed-radix digits, last axis fastest, are the positions in the nested loops.
fn setting(sid: usize) -> Setting {
    let mut rest = sid;
    let mut values = [0; AXES.len()];
    for (value, axis) in values.iter_mut().zip(AXES).rev() {
        *value = axis[rest % axis.len()];
        rest /= axis.len();
    }
    let [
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
    ] = values;
    Setting {
        sid,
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
    }
}

/// The settings to run: those of the full grid with `sid % step == 0`, in `sid` order. `step` must not be 0.
pub fn settings(step: usize) -> Vec<Setting> {
    (0..GRID_SIZE).step_by(step).map(setting).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_axes_span_the_grid() {
        assert_eq!(AXES.iter().map(|axis| axis.len()).product::<usize>(), GRID_SIZE);
    }

    #[test]
    fn generation_order() {
        let all = settings(1);
        assert_eq!(all.len(), GRID_SIZE);
        assert_eq!((all[0].fast, all[0].slow, all[0].hold), (5, 50, 60));
        assert_eq!((all[1].ktgt_t, all[1].hold), (20, 240));
        assert_eq!((all[2].ktgt_t, all[2].hold), (40, 60));
        let last = all[GRID_SIZE - 1];
        assert_eq!((last.sid, last.fast, last.slow, last.hold), (2303, 20, 200, 240));
    }

    #[test]
    fn a_step_keeps_the_numbering() {
        let some = settings(16);
        assert_eq!(some.len(), 144);
        assert_eq!(some[143].sid, 2288);
        assert_eq!(some[1], settings(1)[16]);
        assert_eq!(settings(usize::MAX).len(), 1);
    }
}
