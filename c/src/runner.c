#include "runner.h"

#include <pthread.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>

/* State shared by the workers. Each unit writes only its own result slot. */
struct job {
    const struct plan *plan;
    struct unit_result *results;
    size_t units;
    atomic_size_t next; /* next run unit to take */
};

/* One worker: its thread and its scratch arrays. */
struct worker {
    pthread_t thread;
    struct job *job;
    struct indicators scratch;
};

size_t plan_units(const struct plan *plan) {
    return grid_run_count(plan->step) * plan->dataset->count;
}

size_t plan_sid(const struct plan *plan, size_t r) { return r / plan->dataset->count * plan->step; }

size_t plan_symbol(const struct plan *plan, size_t r) { return r % plan->dataset->count; }

/* Longest symbol: the size of the scratch arrays. */
static size_t longest_symbol(const struct dataset *dataset) {
    size_t longest = 1;
    for (size_t k = 0; k < dataset->count; k++) {
        if (dataset->symbols[k].count > longest) {
            longest = dataset->symbols[k].count;
        }
    }
    return longest;
}

/* Takes units in increasing order until none is left. */
static void work(struct worker *worker) {
    struct job *job = worker->job;
    const struct plan *plan = job->plan;
    for (;;) {
        /* Relaxed is enough: the counter only hands out distinct numbers, and
         * pthread_join() publishes the results to the main thread. */
        const size_t r = atomic_fetch_add_explicit(&job->next, 1, memory_order_relaxed);
        if (r >= job->units) {
            return;
        }
        const struct candles *candles = &plan->dataset->symbols[plan_symbol(plan, r)];
        const struct setting *setting = &plan->grid[plan_sid(plan, r)];
        indicators_compute(&worker->scratch, candles, setting);
        job->results[r] = simulate(candles, &worker->scratch, setting);
    }
}

static void *thread_main(void *arg) {
    work(arg);
    return NULL;
}

/* Starts the workers and waits for them. If a thread cannot start, the units
 * are cancelled so that the threads already running stop early. */
static bool run_threads(struct worker *workers, size_t count, struct job *job, struct error *err) {
    bool ok = true;
    size_t started = 0;
    while (ok && started < count) {
        const int code =
            pthread_create(&workers[started].thread, NULL, thread_main, &workers[started]);
        if (code != 0) {
            atomic_store(&job->next, job->units);
            ok = error_set(err, "cannot start thread %zu: %s", started + 1, strerror(code));
        } else {
            started++;
        }
    }
    for (size_t w = 0; w < started; w++) {
        pthread_join(workers[w].thread, NULL);
    }
    return ok;
}

bool run_units(const struct plan *plan, size_t threads, struct unit_result *results,
               struct error *err) {
    struct job job = {.plan = plan, .results = results, .units = plan_units(plan)};
    atomic_init(&job.next, 0);

    struct worker *workers = calloc(threads, sizeof *workers);
    if (!workers) {
        return error_set(err, "out of memory for %zu workers", threads);
    }
    const size_t capacity = longest_symbol(plan->dataset);
    bool ok = true;
    for (size_t w = 0; ok && w < threads; w++) {
        workers[w].job = &job;
        if (!indicators_alloc(&workers[w].scratch, capacity)) {
            ok = error_set(err, "out of memory for the arrays of worker %zu", w + 1);
        }
    }

    if (ok && threads == 1) {
        work(&workers[0]);
    } else if (ok) {
        ok = run_threads(workers, threads, &job, err);
    }

    for (size_t w = 0; w < threads; w++) {
        indicators_free(&workers[w].scratch);
    }
    free(workers);
    return ok;
}
