// Minimal POSIX thread bridge for the MoonBit worker pool.
//
// The MoonBit runtime uses non-atomic reference counts, so the MoonBit side
// hands each thread objects that no other thread touches (deep copies), and
// reads the result object only after `bench_thread_join` returns.
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <moonbit.h>

// A MoonBit `FuncRef[(Job) -> Result]`: takes ownership of the job and
// returns an owned result.
typedef void *(*bench_worker_fn)(void *);

typedef struct {
  pthread_t tid;
  bench_worker_fn fn;
  void *job;
  void *result;
} bench_thread;

static void *bench_thread_main(void *arg) {
  bench_thread *t = arg;
  t->result = t->fn(t->job);
  return NULL;
}

// Start `fn(job)` on a new thread. Aborts if the thread cannot be created.
MOONBIT_FFI_EXPORT void *bench_thread_spawn(bench_worker_fn fn, void *job) {
  bench_thread *t = malloc(sizeof *t);
  if (t == NULL) {
    fprintf(stderr, "error: out of memory starting a worker thread\n");
    abort();
  }
  t->fn = fn;
  t->job = job;
  t->result = NULL;
  if (pthread_create(&t->tid, NULL, bench_thread_main, t) != 0) {
    fprintf(stderr, "error: cannot start a worker thread\n");
    abort();
  }
  return t;
}

// Wait for the thread and return the result object it produced (owned).
MOONBIT_FFI_EXPORT void *bench_thread_join(void *handle) {
  bench_thread *t = handle;
  if (pthread_join(t->tid, NULL) != 0) {
    fprintf(stderr, "error: cannot join a worker thread\n");
    abort();
  }
  void *result = t->result;
  free(t);
  return result;
}
