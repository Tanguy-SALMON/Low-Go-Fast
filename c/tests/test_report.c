/* Number formatting (vectors of SPEC section 8.4) and hashing. */
#include "hash.h"
#include "report.h"
#include "test.h"

#include <math.h>
#include <string.h>

static bool formats_as(double x, const char *expected) {
    char text[FIXED6_SIZE];
    return format_fixed6(x, text) && strcmp(text, expected) == 0;
}

static void test_format(void) {
    CHECK(formats_as(0.0078125, "0.007812"));
    CHECK(formats_as(-0.0078125, "-0.007812"));
    CHECK(formats_as(2.5e-7, "0.000000"));
    CHECK(formats_as(-2.5e-7, "-0.000000"));
    CHECK(formats_as(5e-7, "0.000000"));
    CHECK(formats_as(1.5e-6, "0.000002"));
    CHECK(formats_as(123.4567885, "123.456789"));
    CHECK(formats_as(-0.0, "-0.000000"));
    CHECK(formats_as(1.0 / 3.0, "0.333333"));

    CHECK(formats_as(0.0, "0.000000"));
    CHECK(formats_as(0.0234375, "0.023438")); /* tie, odd digit: up to even */
    CHECK(formats_as(0.9999999, "1.000000"));
    CHECK(formats_as(5e-324, "0.000000"));
    CHECK(formats_as(9007199254740993.0 * 512.0, "4611686018427387904.000000"));

    char text[FIXED6_SIZE];
    CHECK(!format_fixed6(9223372036854775808.0, text));
    CHECK(!format_fixed6(HUGE_VAL, text));
    CHECK(!format_fixed6((double)NAN, text));
}

static void test_hash(void) {
    CHECK(fnv_byte(FNV_OFFSET, 'a') == UINT64_C(0xaf63dc4c8601ec8c)); /* published vector */
    uint64_t bytes = FNV_OFFSET;
    for (uint8_t b = 8; b >= 1; b--) {
        bytes = fnv_byte(bytes, b);
    }
    CHECK(fnv_u64(FNV_OFFSET, UINT64_C(0x0102030405060708)) == bytes);
    CHECK(double_bits(-2.0) == UINT64_C(0xc000000000000000));
}

static void test_totals(void) {
    const struct unit_result results[] = {{2, 1, 1.5, 7}, {3, 0, -4.0, 9}};
    const struct totals totals = compute_totals(results, 2);
    CHECK(totals.trades == 5 && totals.wins == 1 && totals.net == -2.5);
    CHECK(totals.hash == fnv_u64(fnv_u64(FNV_OFFSET, 7), 9));
}

void test_report(void) {
    test_format();
    test_hash();
    test_totals();
}
