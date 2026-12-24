/* The grid of settings (SPEC section 6). */
#ifndef LANGBENCH_GRID_H
#define LANGBENCH_GRID_H

#include <stddef.h>
#include <stdint.h>

enum { GRID_SIZE = 2304 };

struct setting {
    uint32_t fast;        /* EMA fast period */
    uint32_t slow;        /* EMA slow period */
    uint32_t slope_len;   /* regression window, bars */
    uint32_t slope_min_c; /* minimum slope, hundredths of a bps per bar */
    uint32_t brk;         /* breakout lookback, bars */
    uint32_t rsi_n;       /* RSI period */
    uint32_t rsi_hi;      /* RSI ceiling for longs; shorts use 100 - rsi_hi */
    uint32_t kstop_t;     /* stop distance, tenths of ATR */
    uint32_t ktgt_t;      /* target distance, tenths of ATR */
    uint32_t hold;        /* time exit, bars held */
};

/* Fills `grid` in generation order: the index of a setting is its sid. */
void grid_build(struct setting grid[GRID_SIZE]);

/* Number of settings with sid % step == 0 (`step` >= 1). */
size_t grid_run_count(size_t step);

#endif
