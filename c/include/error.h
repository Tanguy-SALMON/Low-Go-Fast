/* Error text carried back to the caller; only main() prints it. */
#ifndef LANGBENCH_ERROR_H
#define LANGBENCH_ERROR_H

#include <stdbool.h>

struct error {
    char text[512];
};

/* Stores a printf-style message in `err` and returns false, so that a failing
 * function can end with `return error_set(...)`. */
bool error_set(struct error *err, const char *format, ...) __attribute__((format(printf, 2, 3)));

#endif
