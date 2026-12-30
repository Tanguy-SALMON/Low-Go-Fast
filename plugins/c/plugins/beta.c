#include <stdint.h>
double evaluate(const double *closes, int64_t count) {
  double high = closes[0];
  for (int64_t i = 1; i < count; i++) if (closes[i] > high) high = closes[i];
  return high;
}
