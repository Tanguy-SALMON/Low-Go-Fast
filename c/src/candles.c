#include "candles.h"

#include <dirent.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

#pragma STDC FP_CONTRACT OFF

enum { FIELD_COUNT = 6, MAX_SIGNIFICANT_DIGITS = 15, MAX_DECIMALS = 15 };

/* A piece of the file text, not null-terminated. */
struct span {
    const char *text;
    size_t len;
};

static bool is_digit(char c) { return c >= '0' && c <= '9'; }

bool parse_timestamp(const char *text, size_t len, int64_t *out) {
    const bool negative = len > 0 && text[0] == '-';
    size_t i = negative ? 1 : 0;
    if (i == len) {
        return false;
    }
    int64_t value = 0;
    for (; i < len; i++) {
        if (!is_digit(text[i])) {
            return false;
        }
        const int64_t digit = text[i] - '0';
        if (value > (INT64_MAX - digit) / 10) {
            return false;
        }
        value = value * 10 + digit;
    }
    *out = negative ? -value : value;
    return true;
}

bool parse_price(const char *text, size_t len, double *out) {
    /* Powers of ten that a double holds exactly. */
    static const double power_of_ten[MAX_DECIMALS + 1] = {
        1.0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15};

    const bool negative = len > 0 && text[0] == '-';
    int64_t digits = 0;  /* all digits, dot ignored */
    int significant = 0; /* digits from the first non-zero one */
    size_t whole = 0;    /* digits before the dot */
    size_t decimals = 0; /* digits after the dot */
    bool seen_dot = false;

    for (size_t i = negative ? 1 : 0; i < len; i++) {
        const char c = text[i];
        if (c == '.' && !seen_dot) {
            seen_dot = true;
            continue;
        }
        if (!is_digit(c)) {
            return false;
        }
        if (significant > 0 || c != '0') {
            significant++;
        }
        if (seen_dot) {
            decimals++;
        } else {
            whole++;
        }
        if (significant > MAX_SIGNIFICANT_DIGITS || decimals > MAX_DECIMALS) {
            return false;
        }
        digits = digits * 10 + (c - '0');
    }
    if (whole == 0 || (seen_dot && decimals == 0)) {
        return false;
    }

    double value = (double)digits;
    if (decimals > 0) {
        value = value / power_of_ten[decimals];
    }
    *out = negative ? -value : value;
    return true;
}

/* Splits a line at its commas; false unless it has exactly FIELD_COUNT fields. */
static bool split_fields(struct span line, struct span fields[FIELD_COUNT]) {
    size_t field = 0;
    size_t start = 0;
    for (size_t i = 0; i <= line.len; i++) {
        if (i < line.len && line.text[i] != ',') {
            continue;
        }
        if (field == FIELD_COUNT) {
            return false;
        }
        fields[field++] = (struct span){line.text + start, i - start};
        start = i + 1;
    }
    return field == FIELD_COUNT;
}

/* Parses one line into bar `out->count`; returns NULL or what is wrong. */
static const char *parse_candle(struct span line, struct candles *out) {
    struct span fields[FIELD_COUNT];
    if (!split_fields(line, fields)) {
        return "expected 6 comma-separated fields";
    }
    const size_t bar = out->count;
    if (!parse_timestamp(fields[0].text, fields[0].len, &out->ts[bar])) {
        return "bad timestamp";
    }
    if (bar > 0 && out->ts[bar] <= out->ts[bar - 1]) {
        return "timestamp is not increasing";
    }
    double *const prices[] = {out->open, out->high, out->low, out->close};
    for (size_t p = 0; p < sizeof prices / sizeof prices[0]; p++) {
        if (!parse_price(fields[p + 1].text, fields[p + 1].len, &prices[p][bar])) {
            return "bad price";
        }
    }
    if (fields[FIELD_COUNT - 1].len == 0) {
        return "missing volume";
    }
    out->count++;
    return NULL;
}

/* Allocates room for `capacity` bars; false when out of memory. */
static bool candles_alloc(struct candles *candles, size_t capacity) {
    candles->ts = calloc(capacity, sizeof *candles->ts);
    candles->open = calloc(capacity, sizeof *candles->open);
    candles->high = calloc(capacity, sizeof *candles->high);
    candles->low = calloc(capacity, sizeof *candles->low);
    candles->close = calloc(capacity, sizeof *candles->close);
    return candles->ts && candles->open && candles->high && candles->low && candles->close;
}

static size_t count_newlines(const char *text, size_t len) {
    size_t lines = 0;
    for (size_t i = 0; i < len; i++) {
        if (text[i] == '\n') {
            lines++;
        }
    }
    return lines;
}

bool candles_parse(const char *text, size_t len, const char *name, struct candles *out,
                   struct error *err) {
    *out = (struct candles){0};
    /* One more than the newlines: the last line may have no '\n'. */
    if (!candles_alloc(out, count_newlines(text, len) + 1)) {
        candles_free(out);
        return error_set(err, "%s: out of memory", name);
    }

    size_t line_number = 0;
    for (size_t start = 0; start < len;) {
        const char *newline = memchr(text + start, '\n', len - start);
        const size_t end = newline ? (size_t)(newline - text) : len;
        struct span line = {text + start, end - start};
        start = end + 1;
        line_number++;

        if (line.len > 0 && line.text[line.len - 1] == '\r') {
            line.len--;
        }
        if (line.len == 0) {
            continue;
        }
        const char *problem = parse_candle(line, out);
        if (problem) {
            candles_free(out);
            return error_set(err, "%s:%zu: %s", name, line_number, problem);
        }
    }
    return true;
}

void candles_free(struct candles *candles) {
    free(candles->symbol);
    free(candles->ts);
    free(candles->open);
    free(candles->high);
    free(candles->low);
    free(candles->close);
    *candles = (struct candles){0};
}

/* Returns `dir/name` in new memory, or NULL when out of memory. */
static char *join_path(const char *dir, const char *name) {
    const size_t size = strlen(dir) + strlen(name) + 2;
    char *path = malloc(size);
    if (path) {
        snprintf(path, size, "%s/%s", dir, name);
    }
    return path;
}

/* Reads a whole file into new memory; the caller frees `*text`. */
static bool read_file(const char *path, char **text, size_t *len, struct error *err) {
    FILE *file = fopen(path, "rb");
    if (!file) {
        return error_set(err, "%s: %s", path, strerror(errno));
    }
    char *buffer = NULL;
    size_t used = 0;
    size_t capacity = 0;
    bool ok = true;
    while (ok && !feof(file)) {
        if (used == capacity) {
            capacity = capacity ? capacity * 2 : (size_t)1 << 20;
            char *grown = realloc(buffer, capacity);
            if (!grown) {
                ok = error_set(err, "%s: out of memory", path);
                break;
            }
            buffer = grown;
        }
        used += fread(buffer + used, 1, capacity - used, file);
        if (ferror(file)) {
            ok = error_set(err, "%s: read error", path);
        }
    }
    fclose(file);
    if (!ok) {
        free(buffer);
        return false;
    }
    *text = buffer;
    *len = used;
    return true;
}

/* Loads one candle file; the symbol is `name` without ".csv". */
static bool load_symbol(const char *path, const char *name, struct candles *out,
                        struct error *err) {
    char *text = NULL;
    size_t len = 0;
    if (!read_file(path, &text, &len, err)) {
        return false;
    }
    const bool parsed = candles_parse(text, len, path, out, err);
    free(text);
    if (!parsed) {
        return false;
    }
    out->symbol = strndup(name, strlen(name) - strlen(".csv"));
    if (!out->symbol) {
        candles_free(out);
        return error_set(err, "%s: out of memory", path);
    }
    return true;
}

/* scandir() filter: names ending in ".csv". */
static int has_csv_suffix(const struct dirent *entry) {
    const size_t len = strlen(entry->d_name);
    const size_t suffix = strlen(".csv");
    return len >= suffix && strcmp(entry->d_name + len - suffix, ".csv") == 0;
}

/* scandir() order: bytes of the name, independent of the locale. */
static int compare_names(const struct dirent **a, const struct dirent **b) {
    return strcmp((*a)->d_name, (*b)->d_name);
}

/* Appends the file `dir/name` to the dataset if it is a regular file. */
static bool load_entry(const char *dir, const char *name, struct dataset *out, struct error *err) {
    char *path = join_path(dir, name);
    if (!path) {
        return error_set(err, "%s: out of memory", dir);
    }
    struct stat info;
    bool ok = true;
    if (stat(path, &info) != 0) {
        ok = error_set(err, "%s: %s", path, strerror(errno));
    } else if (S_ISREG(info.st_mode)) {
        ok = load_symbol(path, name, &out->symbols[out->count], err);
        out->count += ok ? 1 : 0;
    }
    free(path);
    return ok;
}

bool dataset_load(const char *dir, struct dataset *out, struct error *err) {
    *out = (struct dataset){0};
    struct dirent **entries = NULL;
    const int found = scandir(dir, &entries, has_csv_suffix, compare_names);
    if (found < 0) {
        return error_set(err, "%s: %s", dir, strerror(errno));
    }

    const size_t entry_count = (size_t)found;
    bool ok = true;
    out->symbols = calloc(entry_count + 1, sizeof *out->symbols);
    if (!out->symbols) {
        ok = error_set(err, "%s: out of memory", dir);
    }
    for (size_t i = 0; i < entry_count; i++) {
        ok = ok && load_entry(dir, entries[i]->d_name, out, err);
        free(entries[i]);
    }
    free(entries);

    if (ok && out->count == 0) {
        ok = error_set(err, "%s: no .csv file", dir);
    }
    if (!ok) {
        dataset_free(out);
    }
    return ok;
}

size_t dataset_bars(const struct dataset *dataset) {
    size_t bars = 0;
    for (size_t k = 0; k < dataset->count; k++) {
        bars += dataset->symbols[k].count;
    }
    return bars;
}

void dataset_free(struct dataset *dataset) {
    for (size_t k = 0; k < dataset->count; k++) {
        candles_free(&dataset->symbols[k]);
    }
    free(dataset->symbols);
    *dataset = (struct dataset){0};
}
