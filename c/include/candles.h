/* Candle files: exact decimal parsing and loading (SPEC section 3). */
#ifndef LANGBENCH_CANDLES_H
#define LANGBENCH_CANDLES_H

#include "error.h"

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

/* All candles of one symbol, one array per field, indexed by bar. */
struct candles {
    char *symbol; /* file name without ".csv" */
    size_t count;
    int64_t *ts; /* Unix seconds, strictly increasing */
    double *open;
    double *high;
    double *low;
    double *close;
};

/* Every symbol of a data folder, sorted by file name in byte order. */
struct dataset {
    struct candles *symbols;
    size_t count;
};

/* Parses exactly `len` characters as a signed decimal integer. */
bool parse_timestamp(const char *text, size_t len, int64_t *out);

/* Parses exactly `len` characters as `[-]digits[.digits]` (at most 15
 * significant digits) into the correctly rounded double. */
bool parse_price(const char *text, size_t len, double *out);

/* Parses the text of one candle file. `name` is used in error messages.
 * On success the caller releases `out` with candles_free(). */
bool candles_parse(const char *text, size_t len, const char *name, struct candles *out,
                   struct error *err);

void candles_free(struct candles *candles);

/* Loads every regular `*.csv` file of `dir`. On success the caller releases
 * `out` with dataset_free(). */
bool dataset_load(const char *dir, struct dataset *out, struct error *err);

/* Total number of candles over all symbols. */
size_t dataset_bars(const struct dataset *dataset);

void dataset_free(struct dataset *dataset);

#endif
