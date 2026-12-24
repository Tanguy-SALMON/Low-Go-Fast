/* Command line, grid order and unit numbering. */
#include "cli.h"
#include "grid.h"
#include "runner.h"
#include "test.h"

static void test_cli(void) {
    size_t value = 0;
    CHECK(parse_positive("10", &value) && value == 10);
    const char *const bad[] = {"", "0", "-1", "+1", " 1", "1x", "1.5", "99999999999999999999"};
    for (size_t i = 0; i < sizeof bad / sizeof bad[0]; i++) {
        CHECK(!parse_positive(bad[i], &value));
    }

    char *args[] = {"bin", "data", "out", "4", "16", "extra"};
    struct options options;
    CHECK(parse_options(4, args, &options) && options.threads == 4 && options.step == 1);
    CHECK(parse_options(5, args, &options) && options.step == 16);
    CHECK(!parse_options(3, args, &options));
    CHECK(!parse_options(6, args, &options));
}

static void test_grid(void) {
    static struct setting grid[GRID_SIZE];
    grid_build(grid);
    CHECK(grid[0].fast == 5 && grid[0].slow == 50 && grid[0].hold == 60);
    CHECK(grid[1].hold == 240 && grid[1].ktgt_t == 20);
    CHECK(grid[2].hold == 60 && grid[2].ktgt_t == 40);
    const struct setting *last = &grid[GRID_SIZE - 1];
    CHECK(last->fast == 20 && last->slow == 200 && last->slope_len == 40);
    CHECK(last->slope_min_c == 40 && last->brk == 40 && last->rsi_n == 14);
    CHECK(last->rsi_hi == 80 && last->kstop_t == 25 && last->ktgt_t == 40 && last->hold == 240);
    CHECK(grid_run_count(1) == 2304 && grid_run_count(16) == 144);
    CHECK(grid_run_count(2303) == 2 && grid_run_count(5000) == 1);
}

static void test_plan(void) {
    const struct dataset dataset = {.count = 7};
    const struct plan plan = {.dataset = &dataset, .step = 16};
    CHECK(plan_units(&plan) == 1008);
    CHECK(plan_sid(&plan, 6) == 0 && plan_symbol(&plan, 6) == 6);
    CHECK(plan_sid(&plan, 7) == 16 && plan_symbol(&plan, 7) == 0);
    CHECK(plan_sid(&plan, 1007) == 2288);
}

void test_runner(void) {
    test_cli();
    test_grid();
    test_plan();
}
