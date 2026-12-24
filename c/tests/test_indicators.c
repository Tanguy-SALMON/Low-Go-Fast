/* Indicators against values worked out by hand. */
#include "indicators.h"
#include "test.h"

#include <math.h>

enum { BARS = 20 };

static bool close_to(double a, double b) { return fabs(a - b) < 1e-9; }

static void test_ema(void) {
    const double close[] = {1, 2, 3, 4, 8};
    double out[5] = {-1, -1, -1, -1, -1};
    compute_ema(close, 5, 3, out); /* alpha = 0.5 */
    CHECK(out[1] == -1.0);         /* before the first valid index: untouched */
    CHECK(out[2] == 2.0 && out[3] == 3.0 && out[4] == 5.5);

    double untouched = -1.0;
    compute_ema(close, 2, 3, &untouched);
    CHECK(untouched == -1.0);
}

static void test_atr(void) {
    double high[BARS], low[BARS], close[BARS], out[BARS];
    for (size_t i = 0; i < BARS; i++) {
        high[i] = 11.0;
        low[i] = 9.0;
        close[i] = 10.0;
    }
    high[15] = 26.0; /* gap up: the range to the previous close is 16 */
    low[15] = 25.0;
    compute_atr(high, low, close, BARS, out);
    CHECK(out[14] == 2.0);
    CHECK(out[15] == 3.0);                 /* (2 * 13 + 16) / 14 */
    CHECK(close_to(out[16], 41.0 / 14.0)); /* (3 * 13 + 2) / 14 */
}

static void test_rsi(void) {
    const double mixed[] = {1, 2, 1, 3};
    const double rising[] = {1, 2, 3, 4};
    const double flat[] = {5, 5, 5, 5};
    double out[4];
    compute_rsi(mixed, 4, 2, out);
    CHECK(out[2] == 50.0);
    CHECK(close_to(out[3], 100.0 - 100.0 / 6.0)); /* averages 1.25 and 0.25 */
    compute_rsi(rising, 4, 2, out);
    CHECK(out[2] == 100.0 && out[3] == 100.0);
    compute_rsi(flat, 4, 2, out);
    CHECK(out[2] == 50.0 && out[3] == 50.0);
}

static void test_slope(void) {
    double close[BARS], out[BARS];
    for (size_t i = 0; i < BARS; i++) {
        close[i] = 100.0 + 2.0 * (double)i;
    }
    compute_slope(close, BARS, 5, out);
    CHECK(close_to(out[4], 2.0 / 108.0 * 10000.0));
    CHECK(close_to(out[19], 2.0 / 138.0 * 10000.0));
}

static void test_channel(void) {
    const double high[] = {5, 9, 6, 7, 99};
    const double low[] = {4, 3, 5, 6, 0};
    double top[5], bottom[5];
    compute_channel(high, low, 5, 2, top, bottom);
    CHECK(top[2] == 9.0 && bottom[2] == 3.0);
    CHECK(top[3] == 9.0 && bottom[3] == 3.0);
    CHECK(top[4] == 7.0 && bottom[4] == 5.0); /* bar 4 itself is excluded */
}

void test_indicators(void) {
    test_ema();
    test_atr();
    test_rsi();
    test_slope();
    test_channel();
}
