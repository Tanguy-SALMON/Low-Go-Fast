/* Minimal test support: CHECK counts and reports, and never stops the run. */
#ifndef LANGBENCH_TEST_H
#define LANGBENCH_TEST_H

#include <stdbool.h>

void check(bool passed, const char *text, const char *file, int line);

#define CHECK(condition) check((condition), #condition, __FILE__, __LINE__)

/* One function per tested module. */
void test_candles(void);
void test_indicators(void);
void test_simulate(void);
void test_report(void);
void test_runner(void);

#endif
