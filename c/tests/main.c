#include "test.h"

#include <stdio.h>
#include <stdlib.h>

static int checks;
static int failures;

void check(bool passed, const char *text, const char *file, int line) {
    checks++;
    if (!passed) {
        failures++;
        fprintf(stderr, "%s:%d: FAILED: %s\n", file, line, text);
    }
}

int main(void) {
    test_candles();
    test_indicators();
    test_simulate();
    test_report();
    test_runner();
    printf("%d checks, %d failures\n", checks, failures);
    return failures == 0 ? EXIT_SUCCESS : EXIT_FAILURE;
}
