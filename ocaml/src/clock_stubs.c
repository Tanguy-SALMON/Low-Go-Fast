/* Monotonic clock for the timings: OCaml's stdlib and Unix only offer the wall clock. */
#include <time.h>
#include <caml/mlvalues.h>
#include <caml/alloc.h>

value backtest_monotonic_now(value unit)
{
  struct timespec ts;
  (void)unit;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return caml_copy_double((double)ts.tv_sec + (double)ts.tv_nsec / 1e9);
}
