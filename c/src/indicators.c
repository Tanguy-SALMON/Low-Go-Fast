#include "indicators.h"

#include <math.h>
#include <stdlib.h>

#pragma STDC FP_CONTRACT OFF

bool indicators_alloc(struct indicators *ind, size_t capacity) {
    ind->ema_fast = calloc(capacity, sizeof(double));
    ind->ema_slow = calloc(capacity, sizeof(double));
    ind->atr = calloc(capacity, sizeof(double));
    ind->rsi = calloc(capacity, sizeof(double));
    ind->slope = calloc(capacity, sizeof(double));
    ind->channel_high = calloc(capacity, sizeof(double));
    ind->channel_low = calloc(capacity, sizeof(double));
    if (ind->ema_fast && ind->ema_slow && ind->atr && ind->rsi && ind->slope && ind->channel_high &&
        ind->channel_low) {
        return true;
    }
    indicators_free(ind);
    return false;
}

void indicators_free(struct indicators *ind) {
    free(ind->ema_fast);
    free(ind->ema_slow);
    free(ind->atr);
    free(ind->rsi);
    free(ind->slope);
    free(ind->channel_high);
    free(ind->channel_low);
    *ind = (struct indicators){0};
}

void indicators_compute(struct indicators *ind, const struct candles *candles,
                        const struct setting *setting) {
    const size_t count = candles->count;
    compute_ema(candles->close, count, setting->fast, ind->ema_fast);
    compute_ema(candles->close, count, setting->slow, ind->ema_slow);
    compute_atr(candles->high, candles->low, candles->close, count, ind->atr);
    compute_rsi(candles->close, count, setting->rsi_n, ind->rsi);
    compute_slope(candles->close, count, setting->slope_len, ind->slope);
    compute_channel(candles->high, candles->low, count, setting->brk, ind->channel_high,
                    ind->channel_low);
}

void compute_ema(const double *close, size_t count, size_t n, double *out) {
    if (count < n) {
        return;
    }
    double sum = 0.0;
    for (size_t i = 0; i < n; i++) {
        sum = sum + close[i];
    }
    double ema = sum / (double)n;
    out[n - 1] = ema;

    const double alpha = 2.0 / (double)(n + 1);
    for (size_t i = n; i < count; i++) {
        const double diff = close[i] - ema;
        const double move = alpha * diff;
        ema = ema + move;
        out[i] = ema;
    }
}

/* Largest of the bar's range and its distances to the previous close. */
static double true_range(double high, double low, double prev_close) {
    double range = high - low;
    const double up = fabs(high - prev_close);
    const double down = fabs(low - prev_close);
    if (up > range) {
        range = up;
    }
    if (down > range) {
        range = down;
    }
    return range;
}

void compute_atr(const double *high, const double *low, const double *close, size_t count,
                 double *out) {
    if (count <= ATR_PERIOD) {
        return;
    }
    double sum = 0.0;
    for (size_t i = 1; i <= ATR_PERIOD; i++) {
        sum = sum + true_range(high[i], low[i], close[i - 1]);
    }
    double atr = sum / 14.0;
    out[ATR_PERIOD] = atr;

    for (size_t i = ATR_PERIOD + 1; i < count; i++) {
        const double weighted = atr * 13.0;
        const double total = weighted + true_range(high[i], low[i], close[i - 1]);
        atr = total / 14.0;
        out[i] = atr;
    }
}

/* RSI from the average gain and the average loss. */
static double rsi_value(double avg_gain, double avg_loss) {
    if (avg_loss == 0.0) {
        return avg_gain == 0.0 ? 50.0 : 100.0;
    }
    const double strength = avg_gain / avg_loss;
    const double divisor = 1.0 + strength;
    const double fraction = 100.0 / divisor;
    return 100.0 - fraction;
}

void compute_rsi(const double *close, size_t count, size_t n, double *out) {
    if (count <= n) {
        return;
    }
    double sum_gain = 0.0;
    double sum_loss = 0.0;
    for (size_t i = 1; i <= n; i++) {
        const double change = close[i] - close[i - 1];
        sum_gain = sum_gain + (change > 0.0 ? change : 0.0);
        sum_loss = sum_loss + (change < 0.0 ? -change : 0.0);
    }
    const double period = (double)n;
    const double carried = (double)(n - 1);
    double avg_gain = sum_gain / period;
    double avg_loss = sum_loss / period;
    out[n] = rsi_value(avg_gain, avg_loss);

    for (size_t i = n + 1; i < count; i++) {
        const double change = close[i] - close[i - 1];
        const double weighted_gain = avg_gain * carried;
        const double total_gain = weighted_gain + (change > 0.0 ? change : 0.0);
        avg_gain = total_gain / period;
        const double weighted_loss = avg_loss * carried;
        const double total_loss = weighted_loss + (change < 0.0 ? -change : 0.0);
        avg_loss = total_loss / period;
        out[i] = rsi_value(avg_gain, avg_loss);
    }
}

void compute_slope(const double *close, size_t count, size_t len, double *out) {
    const double half = (double)(len - 1) / 2.0;
    const double sxx = (double)(len * (len * len - 1)) / 12.0;
    for (size_t i = len - 1; i < count; i++) {
        const double *window = close + (i + 1 - len);
        double acc = 0.0;
        for (size_t j = 0; j < len; j++) {
            const double weight = (double)j - half; /* exact half-integer */
            const double product = weight * window[j];
            acc = acc + product;
        }
        const double slope = acc / sxx;
        const double relative = slope / close[i];
        out[i] = relative * 10000.0;
    }
}

void compute_channel(const double *high, const double *low, size_t count, size_t lookback,
                     double *out_high, double *out_low) {
    for (size_t i = lookback; i < count; i++) {
        double highest = high[i - lookback];
        double lowest = low[i - lookback];
        for (size_t j = i - lookback + 1; j < i; j++) {
            if (high[j] > highest) {
                highest = high[j];
            }
            if (low[j] < lowest) {
                lowest = low[j];
            }
        }
        out_high[i] = highest;
        out_low[i] = lowest;
    }
}
