#include <stdint.h>
double evaluate(const double *closes, int64_t count) {
  double sum = 0;
  for (int64_t i = 0; i < count; i++) sum += closes[i];
  return sum / (double)count;
}
