/* Exit rules on a flat market with one hand-made signal. */
#include "hash.h"
#include "simulate.h"
#include "test.h"

enum { BARS = 24, SIGNAL_BAR = 15, ENTRY_BAR = 16 };

/* Candles and indicators that the scenario edits before the run. */
struct scene {
    double open[BARS], high[BARS], low[BARS], close[BARS];
    double ema_fast[BARS], ema_slow[BARS], atr[BARS], rsi[BARS], slope[BARS];
    double channel_high[BARS], channel_low[BARS];
};

/* Periods below ATR_PERIOD: the warm-up ends at bar 14.
 * Stop 1.5 ATR, target 2 ATR, 5 bars held. */
static const struct setting setting = {.fast = 2,
                                       .slow = 3,
                                       .slope_len = 3,
                                       .slope_min_c = 10,
                                       .brk = 2,
                                       .rsi_n = 2,
                                       .rsi_hi = 70,
                                       .kstop_t = 15,
                                       .ktgt_t = 20,
                                       .hold = 5};

/* Flat bars at 100 (range 99.5 - 100.5), ATR 2, and a signal at SIGNAL_BAR:
 * a long has stop 97 and target 104, a short has stop 103 and target 96. */
static struct scene make_scene(bool is_long) {
    struct scene s;
    for (size_t t = 0; t < BARS; t++) {
        s.open[t] = 100.0;
        s.high[t] = 100.5;
        s.low[t] = 99.5;
        s.close[t] = 100.0;
        s.ema_fast[t] = is_long ? 2.0 : 1.0;
        s.ema_slow[t] = is_long ? 1.0 : 2.0;
        s.atr[t] = 2.0;
        s.rsi[t] = 50.0;
        s.slope[t] = is_long ? 1.0 : -1.0;
        s.channel_high[t] = 101.0;
        s.channel_low[t] = 99.0;
    }
    s.channel_high[SIGNAL_BAR] = 99.9;
    s.channel_low[SIGNAL_BAR] = 100.1;
    return s;
}

static struct unit_result run(struct scene *s, size_t count) {
    const struct candles candles = {
        .count = count, .open = s->open, .high = s->high, .low = s->low, .close = s->close};
    const struct indicators ind = {.ema_fast = s->ema_fast,
                                   .ema_slow = s->ema_slow,
                                   .atr = s->atr,
                                   .rsi = s->rsi,
                                   .slope = s->slope,
                                   .channel_high = s->channel_high,
                                   .channel_low = s->channel_low};
    return simulate(&candles, &ind, &setting);
}

/* True for a single trade with this gross result and exit bar. */
static bool one_trade(struct unit_result r, double gross_bps, size_t exit_bar, uint8_t side) {
    const uint64_t hash = fnv_byte(fnv_u64(fnv_u64(FNV_OFFSET, ENTRY_BAR), exit_bar), side);
    const double error = r.net - (gross_bps - 10.0);
    return r.trades == 1 && r.wins == (gross_bps > 10.0 ? 1 : 0) && error < 1e-9 && error > -1e-9 &&
           r.hash == hash;
}

static void test_long_exits(void) {
    struct scene s = make_scene(true);
    CHECK(one_trade(run(&s, BARS), 0.0, ENTRY_BAR + 4, 1));          /* time exit, 5th bar */
    CHECK(one_trade(run(&s, ENTRY_BAR + 2), 0.0, ENTRY_BAR + 1, 1)); /* end of data */

    s.low[17] = 97.0; /* stop and target on the same bar: the stop wins */
    s.high[17] = 104.0;
    CHECK(one_trade(run(&s, BARS), -300.0, 17, 1));
    s.open[17] = 95.0; /* gap below the stop */
    CHECK(one_trade(run(&s, BARS), -500.0, 17, 1));

    s = make_scene(true);
    s.high[ENTRY_BAR] = 104.0; /* target on the entry bar */
    CHECK(one_trade(run(&s, BARS), 400.0, ENTRY_BAR, 1));
    s = make_scene(true);
    s.open[17] = 106.0; /* gap above the target */
    CHECK(one_trade(run(&s, BARS), 600.0, 17, 1));
}

static void test_short_exits(void) {
    struct scene s = make_scene(false);
    CHECK(one_trade(run(&s, BARS), 0.0, ENTRY_BAR + 4, 2));
    s.high[17] = 103.0;
    s.low[17] = 96.0;
    CHECK(one_trade(run(&s, BARS), -300.0, 17, 2));
    s = make_scene(false);
    s.low[17] = 96.0;
    CHECK(one_trade(run(&s, BARS), 400.0, 17, 2));
}

static void test_no_trade(void) {
    struct scene s = make_scene(true);
    CHECK(run(&s, ENTRY_BAR).trades == 0); /* signal on the last bar: no fill */
    s.atr[SIGNAL_BAR] = 0.0;
    const struct unit_result r = run(&s, BARS);
    CHECK(r.trades == 0 && r.hash == FNV_OFFSET);
}

void test_simulate(void) {
    test_long_exits();
    test_short_exits();
    test_no_trade();
}
