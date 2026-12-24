/* Indicators (SPEC section 4).
 *
 * Every function fills `out[first valid index .. count - 1]` and leaves the
 * earlier entries untouched; it writes nothing when the series is too short.
 * Each formula is one rounded operation per statement: do not merge steps. */
#ifndef LANGBENCH_INDICATORS_H
#define LANGBENCH_INDICATORS_H

#include "candles.h"
#include "grid.h"

#include <stdbool.h>
#include <stddef.h>

enum { ATR_PERIOD = 14 };

/* The indicator arrays of one unit; one instance per worker, reused. */
struct indicators {
    double *ema_fast;
    double *ema_slow;
    double *atr;
    double *rsi;
    double *slope;
    double *channel_high;
    double *channel_low;
};

/* Allocates arrays of `capacity` bars; false when out of memory. */
bool indicators_alloc(struct indicators *ind, size_t capacity);

void indicators_free(struct indicators *ind);

/* Recomputes every indicator of `setting` from the candles. */
void indicators_compute(struct indicators *ind, const struct candles *candles,
                        const struct setting *setting);

/* EMA(n) seeded with the mean of the first n closes. Valid from n - 1. */
void compute_ema(const double *close, size_t count, size_t n, double *out);

/* Wilder ATR(14). Valid from 14. */
void compute_atr(const double *high, const double *low, const double *close, size_t count,
                 double *out);

/* Wilder RSI(n) of closes. Valid from n. */
void compute_rsi(const double *close, size_t count, size_t n, double *out);

/* Linear-regression slope over `len` bars, in bps of the close per bar;
 * O(len) per bar on purpose. Valid from len - 1. */
void compute_slope(const double *close, size_t count, size_t len, double *out);

/* Highest high and lowest low of the `lookback` bars before each bar;
 * O(lookback) per bar on purpose. Valid from `lookback`. */
void compute_channel(const double *high, const double *low, size_t count, size_t lookback,
                     double *out_high, double *out_low);

#endif
