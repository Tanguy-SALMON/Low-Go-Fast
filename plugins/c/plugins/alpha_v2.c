#include <stdint.h>
double evaluate(const double *closes, int64_t count) { return closes[count - 1] - closes[0]; }
