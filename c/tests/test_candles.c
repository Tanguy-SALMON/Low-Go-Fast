/* Decimal parsing, candle lines and folder loading. */
#include "candles.h"
#include "test.h"

#include <math.h>
#include <string.h>

static bool price_is(const char *text, double expected) {
    double value = (double)NAN;
    return parse_price(text, strlen(text), &value) && value == expected;
}

static bool price_fails(const char *text) {
    double value;
    return !parse_price(text, strlen(text), &value);
}

static void test_price(void) {
    /* The compiler's literals are correctly rounded: an independent reference. */
    CHECK(price_is("0.1902", 0.1902));
    CHECK(price_is("78151.78", 78151.78));
    CHECK(price_is("0.07464", 0.07464));
    CHECK(price_is("42", 42.0));
    CHECK(price_is("-1.5", -1.5));
    CHECK(price_is("123456789.012345", 123456789.012345));
    CHECK(price_is("0.000000000000001", 1e-15));

    double zero = 1.0;
    CHECK(parse_price("-0.0", 4, &zero) && zero == 0.0 && signbit(zero));

    const char *const bad[] = {"",
                               "-",
                               ".",
                               ".5",
                               "5.",
                               "1.2.3",
                               "1e5",
                               "+1",
                               " 1",
                               "1 ",
                               "--1",
                               "0x1",
                               "1234567890.123456",
                               "nan",
                               "1\r2",
                               "0.0000000000000001"};
    for (size_t i = 0; i < sizeof bad / sizeof bad[0]; i++) {
        CHECK(price_fails(bad[i]));
    }
}

static void test_timestamp(void) {
    int64_t ts = 0;
    CHECK(parse_timestamp("1793796180", 10, &ts) && ts == 1793796180);
    CHECK(parse_timestamp("-5", 2, &ts) && ts == -5);
    CHECK(parse_timestamp("9223372036854775807", 19, &ts) && ts == INT64_MAX);
    CHECK(!parse_timestamp("9223372036854775808", 19, &ts));
    CHECK(!parse_timestamp("", 0, &ts));
    CHECK(!parse_timestamp("-", 1, &ts));
    CHECK(!parse_timestamp("1.0", 3, &ts));
}

/* True when parsing `text` fails with exactly this message. */
static bool parse_fails(const char *text, const char *message) {
    struct candles candles;
    struct error err;
    if (candles_parse(text, strlen(text), "f", &candles, &err)) {
        candles_free(&candles);
        return false;
    }
    return strcmp(err.text, message) == 0;
}

static void test_lines(void) {
    CHECK(parse_fails("1,1,1,1,1\n", "f:1: expected 6 comma-separated fields"));
    CHECK(parse_fails("1,1,1,1,1,1,1\n", "f:1: expected 6 comma-separated fields"));
    CHECK(parse_fails("1,1,1,1,1,\n", "f:1: missing volume"));
    CHECK(parse_fails("1,1,x,1,1,1\n", "f:1: bad price"));
    CHECK(parse_fails("a,1,1,1,1,1\n", "f:1: bad timestamp"));
    CHECK(parse_fails("1,1,1,1,1,1\n1,1,1,1,1,1\n", "f:2: timestamp is not increasing"));
}

static void test_folder(void) {
    struct dataset dataset;
    struct error err;
    const bool loaded = dataset_load("tests/fixtures", &dataset, &err);
    CHECK(loaded);
    if (loaded) {
        CHECK(dataset.count == 2 && dataset_bars(&dataset) == 4);
        CHECK(strcmp(dataset.symbols[0].symbol, "AAA") == 0);
        CHECK(strcmp(dataset.symbols[1].symbol, "BBB") == 0);
        CHECK(dataset.symbols[0].ts[1] == 5);
        const struct candles *b = &dataset.symbols[1];
        CHECK(b->open[0] == 2.0 && b->high[0] == 2.5 && b->low[0] == 1.5 && b->close[0] == 2.25);
        dataset_free(&dataset);
    }
    CHECK(!dataset_load("tests/no-such-folder", &dataset, &err));
}

void test_candles(void) {
    test_price();
    test_timestamp();
    test_lines();
    test_folder();
}
