/* Number formatting, results file and totals (SPEC section 8). */
#ifndef LANGBENCH_REPORT_H
#define LANGBENCH_REPORT_H

#include "error.h"
#include "runner.h"
#include "simulate.h"

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

/* Sign, 19 digits, dot, 6 digits, terminator. */
enum { FIXED6_SIZE = 28 };

/* Writes the exact binary value of `x` rounded once to 6 decimals, ties to
 * even; the sign bit always prints a '-'. Returns false (and writes nothing)
 * when `x` is not finite or |x| >= 2^63. */
bool format_fixed6(double x, char out[FIXED6_SIZE]);

/* The 64 bits of `x`. */
uint64_t double_bits(double x);

/* Sums over the run units, in unit order. */
struct totals {
    uint64_t trades;
    uint64_t wins;
    double net;
    uint64_t hash;
};

struct totals compute_totals(const struct unit_result *results, size_t units);

/* Writes the header and one line per run unit to `path`. */
bool write_results(const char *path, const struct plan *plan, const struct unit_result *results,
                   struct error *err);

#endif
