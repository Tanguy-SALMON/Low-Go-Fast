// stand-alone form of a plugin: one line of closes in, one value out
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
double evaluate(const double *closes, int64_t count);
int main(void) {
  char line[4096];
  while (fgets(line, sizeof line, stdin)) {
    double closes[256]; int64_t n = 0;
    for (char *p = line, *end; n < 256; p = end) { double v = strtod(p, &end); if (end == p) break; closes[n++] = v; }
    printf("%.17g\n", evaluate(closes, n)); fflush(stdout);
  }
}
