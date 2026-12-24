/* LangBench strategy backtest: see ../SPEC.md and README.md. */
#include "candles.h"
#include "cli.h"
#include "error.h"
#include "grid.h"
#include "report.h"
#include "runner.h"

#include <inttypes.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

#ifndef BUILD_LABEL
#error "BUILD_LABEL must be defined by the build (none or light)"
#endif

enum { EXIT_USAGE = 2 };

/* Duration of each phase, seconds. */
struct timings {
    double load;
    double compute;
    double write;
};

/* Monotonic clock, seconds. */
static double now_seconds(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec + (double)ts.tv_nsec / 1e9;
}

/* Prints the four summary lines. */
static bool print_summary(const struct options *options, const struct plan *plan,
                          const struct unit_result *results, const struct timings *timings,
                          struct error *err) {
    const size_t units = plan_units(plan);
    const struct totals totals = compute_totals(results, units);
    char net[FIXED6_SIZE];
    if (!format_fixed6(totals.net, net)) {
        return error_set(err, "total net is out of range");
    }
    printf("lang=c build=%s threads=%zu\n", BUILD_LABEL, options->threads);
    printf("symbols=%zu bars=%zu settings=%d units=%zu\n", plan->dataset->count,
           dataset_bars(plan->dataset), GRID_SIZE, units);
    printf("trades=%" PRIu64 " wins=%" PRIu64 " net_bps=%s net_bits=%016" PRIx64 " hash=%016" PRIx64
           "\n",
           totals.trades, totals.wins, net, double_bits(totals.net), totals.hash);
    printf("load_s=%.3f compute_s=%.3f write_s=%.3f\n", timings->load, timings->compute,
           timings->write);
    if (fflush(stdout) != 0) {
        return error_set(err, "cannot write to stdout");
    }
    return true;
}

/* Computes, writes and reports the units of a loaded dataset. */
static bool run_backtest(const struct options *options, const struct dataset *dataset,
                         struct timings *timings, struct error *err) {
    static struct setting grid[GRID_SIZE];
    grid_build(grid);
    const struct plan plan = {.dataset = dataset, .grid = grid, .step = options->step};

    struct unit_result *results = calloc(plan_units(&plan), sizeof *results);
    if (!results) {
        return error_set(err, "out of memory for the results");
    }
    const double start = now_seconds();
    bool ok = run_units(&plan, options->threads, results, err);
    const double computed = now_seconds();
    ok = ok && write_results(options->out_file, &plan, results, err);
    const double written = now_seconds();

    timings->compute = computed - start;
    timings->write = written - computed;
    ok = ok && print_summary(options, &plan, results, timings, err);
    free(results);
    return ok;
}

int main(int argc, char *argv[]) {
    struct options options;
    if (!parse_options(argc, argv, &options)) {
        fprintf(stderr,
                "usage: %s <data_dir> <out_file> <threads> [step]\n"
                "  threads and step are integers >= 1 (step defaults to 1)\n",
                argc > 0 ? argv[0] : "langbench");
        return EXIT_USAGE;
    }

    struct error err;
    struct dataset dataset;
    struct timings timings = {0};
    const double start = now_seconds();
    bool ok = dataset_load(options.data_dir, &dataset, &err);
    timings.load = now_seconds() - start;
    if (ok) {
        ok = run_backtest(&options, &dataset, &timings, &err);
        dataset_free(&dataset);
    }
    if (!ok) {
        fprintf(stderr, "error: %s\n", err.text);
        return EXIT_FAILURE;
    }
    return EXIT_SUCCESS;
}
