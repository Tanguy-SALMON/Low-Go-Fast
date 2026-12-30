// C has no direct way in: the OCaml runtime is started, then the function is found by name
#include <caml/alloc.h>
#include <caml/callback.h>
#include <caml/memory.h>
#include <caml/mlvalues.h>
#include <stdint.h>
#include <stdio.h>

static double evaluate(const double *closes, int64_t count) {
  CAMLparam0();
  CAMLlocal1(array);
  array = caml_alloc_float_array(count);
  for (int64_t i = 0; i < count; i++) Store_double_flat_field(array, i, closes[i]);
  double v = Double_val(caml_callback(*caml_named_value("evaluate"), array));
  CAMLreturnT(double, v);
}

int main(int argc, char **argv) {
  (void)argc;
  double c[] = {100, 102, 101, 105, 107, 106, 110, 109};
  caml_startup(argv);
  puts(evaluate(c, 8) == 105 ? "ok a C program got 105" : "wrong value");
}
