/* The strategy simulation of one unit (SPEC section 5). */
#ifndef LANGBENCH_SIMULATE_H
#define LANGBENCH_SIMULATE_H

#include "candles.h"
#include "grid.h"
#include "indicators.h"

#include <stdint.h>

/* Result of one unit (one symbol, one setting). */
struct unit_result {
    uint32_t trades;
    uint32_t wins;
    double net;    /* sum of the net trade returns, bps */
    uint64_t hash; /* FNV-1a of the trades */
};

/* Walks the candles once. A signal uses the close of bar t and fills at the
 * open of bar t + 1; when a bar touches both exits, the stop comes first. */
struct unit_result simulate(const struct candles *candles, const struct indicators *ind,
                            const struct setting *setting);

#endif
