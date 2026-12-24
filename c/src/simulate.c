#include "simulate.h"

#include "hash.h"

#include <stdbool.h>

#pragma STDC FP_CONTRACT OFF

/* 3 bps fee + 2 bps slippage per side, two sides. */
static const double round_trip_cost_bps = 10.0;

/* The values double as the side byte of the trade hash. */
enum side { FLAT = 0, LONG = 1, SHORT = 2 };

struct position {
    enum side side;
    size_t entry_bar;
    double entry;
    double stop;
    double target;
};

/* A setting converted to the units used by the simulation. */
struct rules {
    size_t warm;       /* first bar where every indicator is valid */
    double slope_min;  /* bps per bar */
    double rsi_high;   /* longs need an RSI below */
    double rsi_low;    /* shorts need an RSI above */
    double stop_atr;   /* stop distance, ATRs */
    double target_atr; /* target distance, ATRs */
    size_t hold;       /* bars held before the time exit */
};

static size_t max_size(size_t a, size_t b) { return a > b ? a : b; }

static struct rules rules_from(const struct setting *setting) {
    size_t warm = max_size(setting->slow - 1, setting->fast - 1);
    warm = max_size(warm, ATR_PERIOD);
    warm = max_size(warm, setting->rsi_n);
    warm = max_size(warm, setting->slope_len - 1);
    warm = max_size(warm, setting->brk);
    return (struct rules){
        .warm = warm,
        .slope_min = (double)setting->slope_min_c / 100.0,
        .rsi_high = (double)setting->rsi_hi,
        .rsi_low = (double)(100 - setting->rsi_hi),
        .stop_atr = (double)setting->kstop_t / 10.0,
        .target_atr = (double)setting->ktgt_t / 10.0,
        .hold = setting->hold,
    };
}

/* Exit of a long on bar t: stop gap, stop touch, target gap, target touch. */
static bool long_exit(const struct candles *c, const struct position *pos, size_t t, double *px) {
    if (c->open[t] <= pos->stop) {
        *px = c->open[t];
    } else if (c->low[t] <= pos->stop) {
        *px = pos->stop;
    } else if (c->open[t] >= pos->target) {
        *px = c->open[t];
    } else if (c->high[t] >= pos->target) {
        *px = pos->target;
    } else {
        return false;
    }
    return true;
}

/* Exit of a short on bar t: the mirror of long_exit(). */
static bool short_exit(const struct candles *c, const struct position *pos, size_t t, double *px) {
    if (c->open[t] >= pos->stop) {
        *px = c->open[t];
    } else if (c->high[t] >= pos->stop) {
        *px = pos->stop;
    } else if (c->open[t] <= pos->target) {
        *px = c->open[t];
    } else if (c->low[t] <= pos->target) {
        *px = pos->target;
    } else {
        return false;
    }
    return true;
}

/* Whether the position closes on bar t, and at which price. The time exit and
 * the end of the data come last and fill at the close. */
static bool find_exit(const struct candles *c, const struct position *pos, size_t hold, size_t t,
                      double *px) {
    const bool hit = pos->side == LONG ? long_exit(c, pos, t, px) : short_exit(c, pos, t, px);
    if (hit) {
        return true;
    }
    if (t - pos->entry_bar + 1 >= hold || t + 1 == c->count) {
        *px = c->close[t];
        return true;
    }
    return false;
}

/* Adds the trade closed at `px` on bar t to the result. */
static void book_trade(struct unit_result *result, const struct position *pos, size_t t,
                       double px) {
    const double diff = pos->side == LONG ? px - pos->entry : pos->entry - px;
    const double ratio = diff / pos->entry;
    const double gross = ratio * 10000.0;
    const double net = gross - round_trip_cost_bps;
    result->trades++;
    if (net > 0.0) {
        result->wins++;
    }
    result->net = result->net + net;
    result->hash = fnv_u64(result->hash, pos->entry_bar);
    result->hash = fnv_u64(result->hash, t);
    result->hash = fnv_byte(result->hash, (uint8_t)pos->side);
}

/* Signal on the close of bar t; FLAT when there is none. */
static enum side find_signal(const struct candles *c, const struct indicators *ind,
                             const struct rules *rules, size_t t) {
    if (!(ind->atr[t] > 0.0)) {
        return FLAT;
    }
    if (ind->ema_fast[t] > ind->ema_slow[t] && ind->slope[t] > rules->slope_min &&
        ind->rsi[t] < rules->rsi_high && c->close[t] > ind->channel_high[t]) {
        return LONG;
    }
    if (ind->ema_fast[t] < ind->ema_slow[t] && ind->slope[t] < -rules->slope_min &&
        ind->rsi[t] > rules->rsi_low && c->close[t] < ind->channel_low[t]) {
        return SHORT;
    }
    return FLAT;
}

/* Position filled at `entry` on `entry_bar`, exits set from the signal's ATR. */
static struct position open_position(enum side side, size_t entry_bar, double entry, double atr,
                                     const struct rules *rules) {
    const double to_stop = rules->stop_atr * atr;
    const double to_target = rules->target_atr * atr;
    return (struct position){
        .side = side,
        .entry_bar = entry_bar,
        .entry = entry,
        .stop = side == LONG ? entry - to_stop : entry + to_stop,
        .target = side == LONG ? entry + to_target : entry - to_target,
    };
}

struct unit_result simulate(const struct candles *candles, const struct indicators *ind,
                            const struct setting *setting) {
    const struct rules rules = rules_from(setting);
    struct unit_result result = {.hash = FNV_OFFSET};
    struct position pos = {.side = FLAT};

    for (size_t t = 0; t < candles->count; t++) {
        /* 1. Manage the open position on this bar. */
        double px;
        if (pos.side != FLAT && find_exit(candles, &pos, rules.hold, t, &px)) {
            book_trade(&result, &pos, t, px);
            pos.side = FLAT;
        }
        /* 2. Look for a signal on the close; it needs a next bar to fill. */
        if (pos.side == FLAT && t >= rules.warm && t + 1 < candles->count) {
            const enum side side = find_signal(candles, ind, &rules, t);
            if (side != FLAT) {
                pos = open_position(side, t + 1, candles->open[t + 1], ind->atr[t], &rules);
            }
        }
    }
    return result;
}
