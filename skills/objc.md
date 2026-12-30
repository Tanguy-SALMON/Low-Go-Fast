---
name: objc-performance
description: Read before writing, building or optimising Objective-C (Apple clang, ARC, macOS).
---
# Objective-C in one page

## Build (tested: Apple clang 21.0.0, arm64)
- Production: `clang -std=c17 -O3 -fobjc-arc -fmodules -ffp-contract=off -framework Foundation`
- Debug: the same with `-O0 -g`. No level adds C array bounds or overflow checks.
- Checks: `-fsanitize=address,undefined -fno-sanitize-recover=all`; static analyzer: `clang --analyze`.

## Mistakes an LLM makes (the first three were compiler errors here, under `-Werror`)
- `XCTAssert...` without its message, with `-Wpedantic` in C17: "variadic macro ... C23 extension". Add `-Wno-variadic-macro-arguments-omitted` to the test build.
- A local named like a global: `-Wshadow` (not part of `-Wall -Wextra`).
- Passing a nullable pointer to a nonnull parameter: `-Wnullable-to-nonnull-conversion`. Check for nil first.
- Manual `retain`/`release` or `NSAutoreleasePool` under ARC: use `@autoreleasepool { }`.
- Using exceptions for ordinary errors: Cocoa reserves them for programmer errors.

## Speed
- Use `-O3`: 3.37 s against 3.645 s at `-O1` (1 thread, Apple M1, this backtest; two sessions, same C control).
- Hot loops: plain C functions over `double *`; classes only own the memory (`NSMutableData`).
- No `NSNumber`, `NSArray` or message send inside numeric loops.
- One scratch buffer set per worker, allocated once.
- Threads: `NSThread` or GCD; hand out units with `atomic_fetch_add_explicit` (`<stdatomic.h>`), one result slot per unit.
- Put `@autoreleasepool` around each thread body, and inside long loops that create objects.

## Traps
- Clang fuses `a * b + c` by default: `-ffp-contract=off` when bits must match.
- ARC is not exception-safe by default: an exception leaks (`-fobjc-arc-exceptions` changes that). A pool left by an exception is not drained.
- Break retain cycles with `__weak`, including `self` captured by a stored block (`-Warc-retain-cycles` catches only some).
- Messages to nil do nothing and return zero: a missed initialisation is silent.

## Plugins (tested here)
- Link with `-bundle`, not `-dynamiclib`: the dylib with a class stayed mapped after `dlclose`; the bundle left.
- Release every plugin object before `dlclose`/unload, or the host crashes.
- Class names are process-wide: give each plugin a unique one.
- Find the class with `objc_enumerateClasses` + protocol (macOS 13+).
- `@try` in the host catches a plugin's exception; a bad memory access still kills the host.

## Check before saying done
```sh
make none light && make test
make analyze sanitize       # if the Makefile has these targets
cmp out.txt expected.txt    # after 1-thread and N-thread runs
```

## Sources
- `objc/README.md`, `objc/Makefile`, `objc/Sources/`, `REPORT.md`, `RESULTS.md`, `language.html`, `plugins/objc/`
- https://clang.llvm.org/docs/AutomaticReferenceCounting.html
- https://clang.llvm.org/docs/UsersManual.html
