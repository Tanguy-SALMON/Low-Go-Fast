#include "cli.h"

#include <errno.h>
#include <limits.h>
#include <stdlib.h>

bool parse_positive(const char *text, size_t *out) {
    /* strtol() would also accept leading spaces and a sign. */
    if (text[0] < '0' || text[0] > '9') {
        return false;
    }
    char *end = NULL;
    errno = 0;
    const long value = strtol(text, &end, 10);
    if (errno != 0 || *end != '\0' || value < 1 || value > INT_MAX) {
        return false;
    }
    *out = (size_t)value;
    return true;
}

bool parse_options(int argc, char *const argv[], struct options *out) {
    if (argc != 4 && argc != 5) {
        return false;
    }
    *out = (struct options){.data_dir = argv[1], .out_file = argv[2], .step = 1};
    return parse_positive(argv[3], &out->threads) &&
           (argc == 4 || parse_positive(argv[4], &out->step));
}
