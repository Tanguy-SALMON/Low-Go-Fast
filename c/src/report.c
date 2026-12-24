#include "report.h"

#include "hash.h"

#include <errno.h>
#include <inttypes.h>
#include <stdio.h>
#include <string.h>

/* 128-bit integers are a clang/gcc extension, not ISO C17. */
__extension__ typedef unsigned __int128 uint128;

_Static_assert(sizeof(double) == sizeof(uint64_t), "double must be IEEE-754 binary64");

static const char header[] = "sid,symbol,fast,slow,slope_len,slope_min_c,brk,rsi_n,rsi_hi,"
                             "kstop_t,ktgt_t,hold,trades,wins,net_bps,net_bits,hash\n";

uint64_t double_bits(double x) {
    uint64_t bits;
    memcpy(&bits, &x, sizeof bits);
    return bits;
}

/* value / 2^shift, rounded half to even. */
static uint128 shift_right_half_even(uint128 value, unsigned shift) {
    if (shift == 0) {
        return value;
    }
    if (shift >= 128) {
        return 0; /* callers pass value < 2^67: far below one half */
    }
    const uint128 one = 1;
    const uint128 half = one << (shift - 1);
    const uint128 rest = value & ((one << shift) - 1);
    const uint128 quotient = value >> shift;
    const bool round_up = rest > half || (rest == half && (quotient & 1) != 0);
    return quotient + (round_up ? 1 : 0);
}

bool format_fixed6(double x, char out[FIXED6_SIZE]) {
    enum { FRACTION_BITS = 52, EXPONENT_MASK = 0x7ff, EXPONENT_BIAS = 1023 };
    const uint64_t bits = double_bits(x);
    const uint64_t fraction = bits & ((UINT64_C(1) << FRACTION_BITS) - 1);
    const int biased = (int)((bits >> FRACTION_BITS) & EXPONENT_MASK);
    if (biased >= EXPONENT_BIAS + 63) {
        return false; /* |x| >= 2^63, infinity or NaN */
    }

    /* |x| = significand * 2^exponent (biased 0: zero and subnormals). */
    const uint64_t significand = biased == 0 ? fraction : fraction | UINT64_C(1) << FRACTION_BITS;
    const int exponent = (biased == 0 ? 1 : biased) - EXPONENT_BIAS - FRACTION_BITS;

    /* |x| * 10^6 = significand * 5^6 * 2^(exponent + 6). */
    const uint128 product = (uint128)significand * 15625;
    const int shift = exponent + 6;
    const uint128 micros =
        shift >= 0 ? product << shift : shift_right_half_even(product, (unsigned)-shift);

    const uint64_t whole = (uint64_t)(micros / 1000000);
    const uint64_t decimals = (uint64_t)(micros % 1000000);
    snprintf(out, FIXED6_SIZE, "%s%" PRIu64 ".%06" PRIu64, bits >> 63 ? "-" : "", whole, decimals);
    return true;
}

struct totals compute_totals(const struct unit_result *results, size_t units) {
    struct totals totals = {.hash = FNV_OFFSET};
    for (size_t r = 0; r < units; r++) {
        totals.trades += results[r].trades;
        totals.wins += results[r].wins;
        totals.net = totals.net + results[r].net;
        totals.hash = fnv_u64(totals.hash, results[r].hash);
    }
    return totals;
}

/* Writes the line of one unit; false when its net cannot be formatted. */
static bool write_unit(FILE *file, size_t sid, const char *symbol, const struct setting *s,
                       const struct unit_result *result) {
    char net[FIXED6_SIZE];
    if (!format_fixed6(result->net, net)) {
        return false;
    }
    fprintf(file,
            "%zu,%s,%" PRIu32 ",%" PRIu32 ",%" PRIu32 ",%" PRIu32 ",%" PRIu32 ",%" PRIu32
            ",%" PRIu32 ",%" PRIu32 ",%" PRIu32 ",%" PRIu32,
            sid, symbol, s->fast, s->slow, s->slope_len, s->slope_min_c, s->brk, s->rsi_n,
            s->rsi_hi, s->kstop_t, s->ktgt_t, s->hold);
    fprintf(file, ",%" PRIu32 ",%" PRIu32 ",%s,%016" PRIx64 ",%016" PRIx64 "\n", result->trades,
            result->wins, net, double_bits(result->net), result->hash);
    return true;
}

bool write_results(const char *path, const struct plan *plan, const struct unit_result *results,
                   struct error *err) {
    FILE *file = fopen(path, "wb");
    if (!file) {
        return error_set(err, "%s: %s", path, strerror(errno));
    }
    fputs(header, file);
    bool ok = true;
    const size_t units = plan_units(plan);
    for (size_t r = 0; ok && r < units; r++) {
        const size_t sid = plan_sid(plan, r);
        const char *symbol = plan->dataset->symbols[plan_symbol(plan, r)].symbol;
        if (!write_unit(file, sid, symbol, &plan->grid[sid], &results[r])) {
            ok = error_set(err, "%s: net of sid %zu %s is out of range", path, sid, symbol);
        }
    }
    /* The stream keeps its error flag, so one check covers every write. */
    const bool write_failed = ferror(file) != 0;
    const bool close_failed = fclose(file) != 0;
    if (ok && (write_failed || close_failed)) {
        ok = error_set(err, "%s: write error", path);
    }
    return ok;
}
