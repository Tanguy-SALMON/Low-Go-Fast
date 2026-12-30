#include <stdint.h>
double evaluate(const double *closes, int64_t count) { *(volatile double *)0 = closes[count - 1]; return 0; }
