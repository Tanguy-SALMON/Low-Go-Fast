#include "grid.h"

/* The values of one field, in generation order. */
struct axis {
    size_t count;
    uint32_t values[3];
};

/* The axes in nesting order: the first is the outermost loop. */
enum { FAST, SLOW, SLOPE_LEN, SLOPE_MIN, BRK, RSI_N, RSI_HI, KSTOP, KTGT, HOLD, AXIS_COUNT };

static const struct axis axes[AXIS_COUNT] = {
    [FAST] = {3, {5, 10, 20}},   [SLOW] = {3, {50, 100, 200}}, [SLOPE_LEN] = {2, {20, 40}},
    [SLOPE_MIN] = {2, {10, 40}}, [BRK] = {2, {20, 40}},        [RSI_N] = {2, {9, 14}},
    [RSI_HI] = {2, {70, 80}},    [KSTOP] = {2, {15, 25}},      [KTGT] = {2, {20, 40}},
    [HOLD] = {2, {60, 240}},
};

/* The nested loops written as a mixed-radix number: the last axis is the
 * lowest digit of `sid`. */
static struct setting setting_at(size_t sid) {
    uint32_t v[AXIS_COUNT];
    for (size_t a = AXIS_COUNT; a-- > 0;) {
        v[a] = axes[a].values[sid % axes[a].count];
        sid /= axes[a].count;
    }
    return (struct setting){
        .fast = v[FAST],
        .slow = v[SLOW],
        .slope_len = v[SLOPE_LEN],
        .slope_min_c = v[SLOPE_MIN],
        .brk = v[BRK],
        .rsi_n = v[RSI_N],
        .rsi_hi = v[RSI_HI],
        .kstop_t = v[KSTOP],
        .ktgt_t = v[KTGT],
        .hold = v[HOLD],
    };
}

void grid_build(struct setting grid[GRID_SIZE]) {
    for (size_t sid = 0; sid < GRID_SIZE; sid++) {
        grid[sid] = setting_at(sid);
    }
}

size_t grid_run_count(size_t step) { return (GRID_SIZE - 1) / step + 1; }
