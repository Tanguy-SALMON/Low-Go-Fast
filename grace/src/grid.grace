//! The fixed grid of strategy settings.

/// One combination of strategy parameters; `sid` is its position in the grid.
pub struct Setting {
    pub sid: i64,
    pub fast: i64,
    pub slow: i64,
    pub slope_len: i64,
    pub slope_min_c: i64,
    pub brk: i64,
    pub rsi_n: i64,
    pub rsi_hi: i64,
    pub kstop_t: i64,
    pub ktgt_t: i64,
    pub hold: i64,
}

/// Generates the 2,304 settings, the last parameter varying fastest.
pub fn all_settings() -> Vec[Setting] {
    var out: Vec[Setting] = Vec.new()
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
                                            out.push(Setting {
                                                sid: out.len(),
                                                fast: fast,
                                                slow: slow,
                                                slope_len: slope_len,
                                                slope_min_c: slope_min_c,
                                                brk: brk,
                                                rsi_n: rsi_n,
                                                rsi_hi: rsi_hi,
                                                kstop_t: kstop_t,
                                                ktgt_t: ktgt_t,
                                                hold: hold,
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
    out
}

/// Keeps the settings whose `sid` is a multiple of `step`.
pub fn every(settings: Vec[Setting], step: i64) -> Vec[Setting]
    requires step >= 1
{
    var out: Vec[Setting] = Vec.new()
    for s in settings {
        if s.sid % step == 0 { out.push(s) }
    }
    out
}

test "grid size and order" {
    let all = all_settings()
    assert all.len() == 2304
    assert all[1].hold == 240 && all[1].fast == 5
    assert all[2].ktgt_t == 40 && all[2].hold == 60
    let last = all[2303]
    assert last.sid == 2303 && last.fast == 20 && last.slow == 200 && last.hold == 240
}

test "step keeps multiples only" {
    let picked = every(all_settings(), 16)
    assert picked.len() == 144
    assert picked[143].sid == 2288
}
