/* Command line (SPEC section 1). */
#ifndef LANGBENCH_CLI_H
#define LANGBENCH_CLI_H

#include <stdbool.h>
#include <stddef.h>

struct options {
    const char *data_dir;
    const char *out_file;
    size_t threads;
    size_t step;
};

/* Parses a whole string as a decimal integer in 1 .. INT_MAX. */
bool parse_positive(const char *text, size_t *out);

/* Reads `<data_dir> <out_file> <threads> [step]`; false on a usage error. */
bool parse_options(int argc, char *const argv[], struct options *out);

#endif
