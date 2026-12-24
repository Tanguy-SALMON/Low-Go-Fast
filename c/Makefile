# LangBench backtest in C17.
#   make            both builds: build/none/langbench (-O0), build/light/langbench (-O1)
#   make test       unit tests, compiled and run in both builds
#   make verify     step 16 at 1 and 10 threads in both builds, compared with expected/
#   make verify-full  step 1 at 10 threads, light build
#   make format / make format-check / make clean

CC       := clang
CPPFLAGS := -Iinclude -D_POSIX_C_SOURCE=200809L
WARNINGS := -Wall -Wextra -Wpedantic -Wshadow -Wconversion -Wsign-conversion \
            -Wdouble-promotion -Wstrict-prototypes -Wmissing-prototypes
# -ffp-contract=off: clang fuses a*b+c by default, which would change the last bits.
CFLAGS   := -std=c17 -ffp-contract=off -pthread $(WARNINGS)
LDFLAGS  := -pthread

OPT_none  := -O0
OPT_light := -O1
BUILDS    := none light

LIB_SRC  := $(filter-out src/main.c,$(wildcard src/*.c))
TEST_SRC := $(wildcard tests/*.c)
SOURCES  := $(wildcard include/*.h src/*.c tests/*.c)

DATA     := ../data
EXPECTED := ../expected
OUT      := ../out

CLANG_FORMAT ?= $(shell command -v clang-format || xcrun --find clang-format)

.PHONY: all none light test verify verify-full format format-check clean
.DELETE_ON_ERROR:

all: $(BUILDS)

# Rules for one build; $(1) is its label.
define BUILD_RULES
$(1): build/$(1)/langbench

build/$(1)/%.o: %.c Makefile
	@mkdir -p $$(@D)
	$$(CC) $$(CPPFLAGS) -DBUILD_LABEL='"$(1)"' $$(CFLAGS) $$(OPT_$(1)) -MMD -MP -c $$< -o $$@

build/$(1)/langbench: $$(LIB_SRC:%.c=build/$(1)/%.o) build/$(1)/src/main.o
	$$(CC) $$(LDFLAGS) $$^ -o $$@

build/$(1)/tests/run: $$(LIB_SRC:%.c=build/$(1)/%.o) $$(TEST_SRC:%.c=build/$(1)/%.o)
	$$(CC) $$(LDFLAGS) $$^ -o $$@

-include $$(patsubst %.c,build/$(1)/%.d,$$(LIB_SRC) src/main.c $$(TEST_SRC))
endef
$(foreach build,$(BUILDS),$(eval $(call BUILD_RULES,$(build))))

test: $(BUILDS:%=build/%/tests/run)
	build/none/tests/run
	build/light/tests/run

verify: all
	@mkdir -p $(OUT)
	set -e; for b in $(BUILDS); do for t in 1 10; do \
	  build/$$b/langbench $(DATA) $(OUT)/c-$$b-step16-t$$t.txt $$t 16; \
	  cmp $(OUT)/c-$$b-step16-t$$t.txt $(EXPECTED)/step16.txt; \
	  echo "cmp ok: $$b step=16 threads=$$t"; \
	done; done

verify-full: light
	@mkdir -p $(OUT)
	build/light/langbench $(DATA) $(OUT)/c-light-step1-t10.txt 10
	cmp $(OUT)/c-light-step1-t10.txt $(EXPECTED)/step1.txt
	@echo "cmp ok: light step=1 threads=10"

format:
	$(CLANG_FORMAT) -i $(SOURCES)

format-check:
	$(CLANG_FORMAT) --dry-run --Werror $(SOURCES)

clean:
	rm -rf build
