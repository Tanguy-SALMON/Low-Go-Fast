/// Command line of the backtest: `langbench <data_dir> <out_file> <threads> [step]` (SPEC.md section 1).

@import Foundation;

#import "LBBacktest.h"
#import "LBFormat.h"
#import "LBSetting.h"

#ifndef LB_BUILD_LABEL
#error "define LB_BUILD_LABEL (none or light); the Makefile does it"
#endif

enum { LBExitUsage = 2 };

/// The validated command line.
typedef struct {
    const char *dataPath;
    const char *outPath;
    NSInteger threads;
    NSInteger step;
} LBOptions;

/// Parses a whole argument as a decimal integer of at least 1.
static BOOL LBParsePositive(const char *text, NSInteger *value) {
    int64_t parsed = 0;
    if (!LBParseTimestamp(text, strlen(text), &parsed) || parsed < 1) {
        return NO;
    }
    *value = (NSInteger)parsed;
    return YES;
}

/// Fills the options from the arguments. Returns NO when they do not match the usage.
static BOOL LBParseOptions(int argc, const char *argv[], LBOptions *options) {
    if (argc != 4 && argc != 5) {
        return NO;
    }
    *options = (LBOptions){.dataPath = argv[1], .outPath = argv[2], .step = 1};
    return LBParsePositive(argv[3], &options->threads) &&
           (argc == 4 || LBParsePositive(argv[4], &options->step));
}

/// Monotonic clock, seconds.
static double LBNow(void) { return (double)clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1e9; }

/// Loads, computes, writes the results file and prints the summary.
static BOOL LBRun(LBOptions options, NSError **error) {
    const double loadStart = LBNow();
    NSURL *directory = [NSURL fileURLWithFileSystemRepresentation:options.dataPath
                                                      isDirectory:YES
                                                    relativeToURL:nil];
    NSArray<LBCandleSeries *> *series = [LBCandleSeries seriesInDirectory:directory error:error];
    if (!series) {
        return NO;
    }
    const double loadEnd = LBNow();

    LBBacktest *backtest = [[LBBacktest alloc] initWithSeries:series step:options.step];
    const double computeStart = LBNow();
    [backtest runWithThreads:options.threads];
    const double computeEnd = LBNow();

    NSURL *output = [NSURL fileURLWithFileSystemRepresentation:options.outPath
                                                   isDirectory:NO
                                                 relativeToURL:nil];
    if (![[backtest resultsData] writeToURL:output options:0 error:error]) {
        return NO;
    }
    const double writeEnd = LBNow();

    NSInteger bars = 0;
    for (LBCandleSeries *one in series) {
        bars += one.bars.count;
    }
    const LBTotals totals = [backtest totals];
    printf("lang=objc build=%s threads=%ld\n", LB_BUILD_LABEL, options.threads);
    printf("symbols=%lu bars=%ld settings=%d units=%ld\n", series.count, bars, LBGridSize,
           backtest.unitCount);
    printf("trades=%ld wins=%ld net_bps=%s net_bits=%s hash=%s\n", totals.trades, totals.wins,
           LBFormatFixed6(totals.net).UTF8String, LBFormatHex64(LBDoubleBits(totals.net)).UTF8String,
           LBFormatHex64(totals.hash).UTF8String);
    printf("load_s=%.3f compute_s=%.3f write_s=%.3f\n", loadEnd - loadStart, computeEnd - computeStart,
           writeEnd - computeEnd);
    return YES;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        LBOptions options;
        if (!LBParseOptions(argc, argv, &options)) {
            fprintf(stderr, "usage: langbench <data_dir> <out_file> <threads> [step]\n"
                            "  threads and step are integers >= 1 (step defaults to 1)\n");
            return LBExitUsage;
        }
        NSError *error = nil;
        if (!LBRun(options, &error)) {
            fprintf(stderr, "error: %s\n", error.localizedDescription.UTF8String);
            return EXIT_FAILURE;
        }
    }
    return EXIT_SUCCESS;
}
