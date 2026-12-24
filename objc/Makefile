# LangBench strategy backtest, Objective-C.
#   make none | light | test | sanitize | analyze | format | format-check | clean
CC       := clang
BUILD    := build
LIB_SRC  := $(wildcard Sources/*.m)
APP_SRC  := $(LIB_SRC) $(wildcard CLI/*.m)
TEST_SRC := $(LIB_SRC) $(wildcard Tests/*.m)
ALL_SRC  := $(wildcard Sources/*.[hm] CLI/*.m Tests/*.m)

WARN     := -Wall -Wextra -Wpedantic -Wconversion -Wshadow -Wstrict-prototypes -Wmissing-prototypes \
            -Wnullable-to-nonnull-conversion -Werror
# -ffp-contract=off: clang fuses a*b+c by default on arm64, which SPEC.md section 2 forbids.
CFLAGS   := -std=c17 -fobjc-arc -fmodules -ffp-contract=off $(WARN) -ISources
LDFLAGS  := -framework Foundation

OPT_none  := -O0
OPT_light := -O1

XCT_DIR  = $(shell xcrun --show-sdk-platform-path)/Developer/Library/Frameworks
# XCTAssert macros are called without their optional message, which -Wpedantic reports before C23.
XCTFLAGS = -Wno-variadic-macro-arguments-omitted -bundle -F$(XCT_DIR) -Wl,-rpath,$(XCT_DIR) -framework XCTest
SAN      := -fsanitize=address,undefined -fno-sanitize-recover=all

.PHONY: all none light test sanitize analyze format format-check clean
all: none light
none light: %: $(BUILD)/%/langbench

$(BUILD)/none/langbench $(BUILD)/light/langbench: $(BUILD)/%/langbench: $(APP_SRC) $(wildcard Sources/*.h) Makefile
	@mkdir -p $(@D)
	$(CC) $(OPT_$*) $(CFLAGS) -DLB_BUILD_LABEL='"$*"' $(APP_SRC) $(LDFLAGS) -o $@

# An XCTest bundle: a Mach-O bundle inside <name>.xctest/Contents/MacOS plus its Info.plist.
$(BUILD)/LangBenchTests.xctest/Contents/MacOS/LangBenchTests: $(TEST_SRC) $(wildcard Sources/*.h) Tests/Info.plist Makefile
	@mkdir -p $(@D)
	cp Tests/Info.plist $(BUILD)/LangBenchTests.xctest/Contents/Info.plist
	$(CC) -O0 -g $(CFLAGS) $(TEST_SRC) $(LDFLAGS) $(XCTFLAGS) -o $@

test: $(BUILD)/LangBenchTests.xctest/Contents/MacOS/LangBenchTests
	xcrun xctest $(BUILD)/LangBenchTests.xctest

# The command-line tool with the address and undefined-behaviour sanitizers (a check, not a benchmark build).
sanitize:
	@mkdir -p $(BUILD)/sanitize
	$(CC) -O1 -g $(SAN) $(CFLAGS) -DLB_BUILD_LABEL='"sanitize"' $(APP_SRC) $(LDFLAGS) -o $(BUILD)/sanitize/langbench

analyze:
	$(CC) --analyze -Xclang -analyzer-output=text $(CFLAGS) -DLB_BUILD_LABEL='"analyze"' $(APP_SRC)

format:
	xcrun clang-format -i $(ALL_SRC)

format-check:
	xcrun clang-format --dry-run --Werror $(ALL_SRC)

clean:
	rm -rf $(BUILD)
