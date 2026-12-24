/* Runs the units on the main thread or on worker threads (SPEC section 7). */
#ifndef LANGBENCH_RUNNER_H
#define LANGBENCH_RUNNER_H

#include "candles.h"
#include "error.h"
#include "grid.h"
#include "simulate.h"

#include <stdbool.h>
#include <stddef.h>

/* What to run. Run unit r is setting (r / symbols) * step on symbol
 * r % symbols, so r follows the unit order of the specification. */
struct plan {
    const struct dataset *dataset;
    const struct setting *grid; /* GRID_SIZE settings */
    size_t step;
};

/* Number of units that are run. */
size_t plan_units(const struct plan *plan);

/* Setting id and symbol index of run unit `r`. */
size_t plan_sid(const struct plan *plan, size_t r);
size_t plan_symbol(const struct plan *plan, size_t r);

/* Computes `results[0 .. plan_units() - 1]`. One thread means the main thread;
 * more means that many workers. The results do not depend on `threads`. */
bool run_units(const struct plan *plan, size_t threads, struct unit_result *results,
               struct error *err);

#endif
