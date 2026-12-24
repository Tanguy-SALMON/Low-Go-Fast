# Problems in V worth reporting to github.com/vlang/v

Checked 2026-12-25 on macOS arm64 with V 0.5.3 `f49c872` (installed) and V master `08fef76` (2026-12-24, built in a temporary folder).
Nothing was posted. Each block under "Issue body" follows V's bug report form and can be pasted as it is.

**Answer on `-prod`:** the very slow `-prod` programs were a real V bug, but it is already reported
([#32909](https://github.com/vlang/v/issues/32909)) and fixed on master since 2026-12-11. Do not report it; update V.

| # | Problem | 0.5.3 | master | Existing issue found | Report? |
|---|---|---|---|---|---|
| 1 | Struct named `T`, `S`, `S2`...: a copy reads the wrong memory | yes | yes | none (#33210, #35222 are related) | **yes, first** |
| 2 | macOS: 16 KB kept for every ended thread | yes | yes | none | **yes** (one-line fix tested) |
| 3 | `-live`: panic or endless loop when a live function makes a closure | yes | yes | none | **yes** |
| 4 | `${x:.6f}` rounds differently from `strconv.format_fl` and C | yes | yes | none | yes |
| 5 | `v vet -p`: false "seems incomplete" on private functions | yes | yes | none | yes (one-line fix tested) |
| 6 | Closure passed to a function is never freed | yes | yes | [#27445](https://github.com/vlang/v/issues/27445), closed | optional: partly by design |

---

## 1. Struct with a one-letter name: copy of a `mut` parameter reads the wrong memory

Status: reproduced on 0.5.3 and on master. The most serious one: wrong values, no error, no warning.

### Issue body

**Title:** Copying a `mut` parameter whose struct is named `T` / `S` / `S2` reads the address of the pointer (garbage values, stack-buffer-overflow)

**Describe the bug**

When a local copy of a `mut` parameter is moved to the heap, and the struct has a name that looks like a generic parameter (one capital letter, optionally followed by a digit), the generated C copies the pointer variable instead of the struct. The copy contains stack garbage. Renaming the struct from `T` to `Tt` fixes it.

The documentation says that concrete struct names can be a single capital letter ("Structs" section).

**Reproduction Steps**

```v
struct T {
mut:
	x int
	y int
}

fn (mut t T) copy() &T {
	c := t
	return &c
}

fn main() {
	mut t := T{5, 7}
	c := t.copy()
	println('${c.x} ${c.y}')
}
```

It also happens without returning a reference when the struct is `@[heap]`:

```v
@[heap]
struct S {
mut:
	n int
	k int
}

fn (mut s S) show() {
	c := s
	println('${c.n} ${c.k}')
}

fn main() {
	mut s := &S{5, 7}
	s.show()
}
```

**Expected Behavior**

`5 7`

**Current Behavior**

Garbage that changes at each run, for example `6160735448 6160735472`. There is no compiler error or warning.

With the second program, the names `A`, `C`, `K`, `S`, `T`, `X`, `Z` and `S2` fail; `Ab`, `AB` and `Point` are correct.

Generated C of the second program:

```c
main__S* __esc_0 = s;                                       // wrong: should be `main__S __esc_0 = *s;`
main__S* c = (main__S*)(memdup(&__esc_0, sizeof(main__S))); // copies sizeof(S) bytes from the address of a pointer
```

With the struct named `Point` the first line is `main__Point __esc_0 = *s;`, which is correct.

AddressSanitizer (`-cc clang -cflags '-fsanitize=address -g' -gc none`) on the second program, with the struct named `T`:

```
ERROR: AddressSanitizer: stack-buffer-overflow
READ of size 16
    #0 __asan_memcpy
    #1 memdup
    #2 T__show
```

**Possible Solution**

The type name seems to be taken for an unresolved generic placeholder, so the `mut` parameter is not dereferenced in the initializer built by `heap_escaping_source_decl` (`vlib/v/transform/transform.v`). I did not find the exact check. A declared struct with that name should win over the placeholder rule.

**Additional Information/Context**

Possibly the same family as #33210 and #35222, but no generic code is involved here.

**V version:** V 0.5.3 08fef76 (also V 0.5.3 f49c872)

**Environment details:** see the block at the end of this file

---

## 2. macOS: every ended thread keeps 16 KB

Status: reproduced on 0.5.3 and on master. Cause proven, one-line fix tested on a temporary copy of master.

### Issue body

**Title:** macOS: the signal stack of every ended thread is never unmapped (`sigaltstack(SS_DISABLE)` fails with ENOMEM), about 16 KB leaked per `spawn`

**Describe the bug**

Each spawned thread gets an alternate signal stack. When the thread ends, `v_thread_signal_stack_leave` disables it and then calls `munmap`. On macOS the disable call fails because `ss_size` is 0, so `munmap` is skipped and the memory is kept until the process exits. A long-running program that spawns short threads grows without limit.

**Reproduction Steps**

```v
import os

fn work() {}

fn footprint() string {
	return os.exec(['/usr/bin/footprint', '-p', os.getpid().str()]).output.split_into_lines().filter(it.contains('phys_footprint:'))[0].trim_space()
}

fn main() {
	println(footprint())
	for _ in 0 .. 4 {
		for _ in 0 .. 5_000 {
			t := spawn work()
			t.wait()
		}
		println(footprint())
	}
}
```

**Expected Behavior**

The footprint stays flat: every thread was joined.

**Current Behavior**

```
phys_footprint: 2368 KB
phys_footprint: 81 MB
phys_footprint: 159 MB
phys_footprint: 237 MB
phys_footprint: 316 MB
```

The system call alone, in C:

```c
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <errno.h>
#include <sys/mman.h>

int main(void) {
	stack_t s = {0};
	s.ss_size = 65536;
	s.ss_sp = mmap(0, 65536, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0);
	printf("set %d\n", sigaltstack(&s, 0));
	stack_t d = {0};
	d.ss_flags = SS_DISABLE;
	int r = sigaltstack(&d, 0);
	printf("disable, ss_size 0: %d %s\n", r, r ? strerror(errno) : "");
	d.ss_size = MINSIGSTKSZ;
	printf("disable, ss_size MINSIGSTKSZ: %d\n", sigaltstack(&d, 0));
}
```

```
set 0
disable, ss_size 0: -1 Cannot allocate memory
disable, ss_size MINSIGSTKSZ: 0
```

**Possible Solution**

In `vlib/builtin/segfault_handler_nix.c`, `v_thread_signal_stack_leave`:

```diff
 	ss.ss_flags = SS_DISABLE;
+	ss.ss_size = MINSIGSTKSZ; // macOS checks the size also with SS_DISABLE
 	if (sigaltstack(&ss, NULL) == 0) {
```

With this line the same program stays between 2400 KB and 2560 KB.

**Additional Information/Context**

Tested only on macOS arm64. I did not check Linux or the BSDs.

**V version:** V 0.5.3 08fef76 (also V 0.5.3 f49c872)

**Environment details:** see the block at the end of this file

---

## 3. `-live`: a closure made in a live function panics or never returns

Status: reproduced on 0.5.3 and on master.

### Issue body

**Title:** `-live`: creating a capturing closure inside a `@[live]` function panics with "division by zero" in `closure_alloc` (endless loop with clang)

**Describe the bug**

With hot code reloading, a `@[live]` function that creates a capturing closure stops the program at its first call.

**Reproduction Steps**

```v
@[live]
fn tick(x int) int {
	f := fn [x] () int {
		return x + 1
	}
	return f()
}

fn main() {
	println(tick(1))
}
```

```sh
v -live run a.v
v -live -cc clang -o a a.v && ./a
```

**Expected Behavior**

Prints `2`, as it does without `-live`, or as it does with `-live` when the function returns `x + 1` directly.

**Current Behavior**

Default compiler (TCC):

```
V panic: division by zero
closure.closure_alloc()
closure.closure_init_body()
closure.closure_init_once_platform()
closure.closure_ensure_initialized()
closure.closure_create_with_data_and_drop()
```

With `-cc clang` the program prints nothing and was still running when I stopped it after 5 seconds.

A closure created outside the live function, which calls the live function, works.

**Possible Solution**

I did not prove the cause. `closure_alloc` computes `g_closure.v_page_size / closure_size`, and `closure_size` is a const. It looks as if the reloaded shared library has its own copy of `closure_size` that is still 0 (its consts not initialised). On arm64 an integer division by zero gives 0 instead of a trap, which could explain the different behaviour with clang.

**V version:** V 0.5.3 08fef76 (also V 0.5.3 f49c872)

**Environment details:** see the block at the end of this file

---

## 4. `${x:.6f}` rounds differently from `strconv.format_fl` and from C

Status: reproduced on 0.5.3 and on master. The maintainers may call part of it intended: the `strconv` README says that
interpolation keeps "its existing rounding behaviour". What is reported is the disagreement between two V functions.

Halves rounded up (`${2.5:.0f}` gives `3`, C gives `2`) are documented for `strconv` and are not part of the report.

### Issue body

**Title:** `${x:.Nf}` rounds the shortest decimal text, not the exact value: `${5e-7:.6f}` is `0.000001`, `strconv.format_fl` gives `0.000000`

**Describe the bug**

`strconv.format_fl` is documented to round the exact binary value half up. String interpolation with the same precision rounds the shortest decimal representation instead. When that text ends exactly on a half but the real value is just below it, interpolation rounds up and is wrong by one unit in the last digit.

**Reproduction Steps**

```v
import strconv

fn C.printf(&char, ...voidptr) int

fn main() {
	x := 5e-7 // the exact value is 4.99999999999999977e-07
	println('${x:.6f}')
	println(strconv.format_fl(x, len1: 6))
	C.printf(c'%.6f\n', x)
	println('${0.285:.2f} ${strconv.format_fl(0.285, len1: 2)}')
	println('${1.25:.1f} ${1.25:.1e}')
}
```

**Expected Behavior**

Interpolation and `format_fl` agree:

```
0.000000
0.000000
0.000000
0.28 0.28
```

**Current Behavior**

```
0.000001
0.000000
0.000000
0.29 0.28
1.3 1.2e+00
```

`${0.1234565:.6f}` is another case: `0.123457`, while `format_fl` and C give `0.123456` (the exact value is 0.12345649999...).

The last line shows a second difference: `.1f` rounds a half up and `.1e` rounds it to even. The documentation states half to even for `e` and `g`, but I found no rule for `f`.

**Possible Solution**

The generated helper `v_f64_fixed_buf` (`vlib/v/gen/c/cleanc.v`) starts from the shortest decimal digits. When the dropped digits are exactly a half, it adds `0.5 * 10^-precision` in floating point and formats again. It could use the exact digits there, as `v_f64_snprintf` and `strconv` already do. If the current result is intended, a sentence in the "String interpolation" section would help.

**V version:** V 0.5.3 08fef76 (also V 0.5.3 f49c872)

**Environment details:** see the block at the end of this file

---

## 5. `v vet -p`: false warnings on documented private functions

Status: reproduced on 0.5.3 and on master. One-line fix tested on a temporary copy of master.

### Issue body

**Title:** `v vet -p` reports "The documentation seems incomplete" for every private function with a correct one-line comment

**Describe the bug**

With `-p`, a private function with a correct one-line doc comment is always reported as incomplete. The same comment on a `pub fn` is accepted.

**Reproduction Steps**

```v
module sample

// double returns n * 2.
fn double(n int) int {
	return n * 2
}

// half returns n / 2.
pub fn half(n int) int {
	return n / 2
}

// Something unrelated to the function name,
// on two lines.
fn third(n int) int {
	return n / 3
}
```

```sh
v vet -p sample.v
```

**Expected Behavior**

One warning, for `third`: a function name is missing from the documentation.

**Current Behavior**

```
sample.v:4: warning: The documentation for "fn double(n int) int" seems incomplete.
sample.v:15: warning: The documentation for "fn third(n int) int" seems incomplete.
```

**Possible Solution**

`ident_fn_name` in `cmd/tools/vvet/vvet.v` searches for `' fn '` with a leading space. A line that starts with `fn ` has none, so the name is empty, and `'// ${fn_name}'` then matches any comment. This change gives the expected result:

```diff
-	mut fn_idx := line.index(' fn ') or { return '' }
+	mut fn_idx := if line.starts_with('fn ') { -1 } else { line.index(' fn ') or { return '' } }
```

**V version:** V 0.5.3 08fef76 (also V 0.5.3 f49c872)

**Environment details:** see the block at the end of this file

---

## 6. Optional: a closure passed to a function is never freed

Status: reproduced on 0.5.3 and on master, but partly by design. Issue #27445 was closed after V added a manual tool
(`closure.Lifetime`). V now frees a closure that is only called locally, or passed to `filter`. It does not free one passed to a
function or to `sort_with_compare`. Report it as a request, not as a crash.

### Issue body

**Title:** Capturing closures passed directly to a function or to `sort_with_compare` are never released (follow-up of #27445)

**Describe the bug**

A capturing closure used only as a call argument stays in the global closure table with everything it captured, although nothing can reach it after the call. In a long-running program, a comparator that captures data keeps that data at every sort.

**Reproduction Steps**

```v
fn live() u64 {
	gc_collect()
	gc_collect()
	h := gc_heap_usage()
	return u64(h.heap_size - h.free_bytes) / 1_000_000
}

fn call(f fn () int) int {
	return f()
}

fn local() {
	d := []u8{len: 1_000_000, init: 1}
	f := fn [d] () int {
		return d.len
	}
	f()
}

fn passed() {
	d := []u8{len: 1_000_000, init: 1}
	call(fn [d] () int {
		return d.len
	})
}

fn comparator() {
	d := []int{len: 125_000, init: index}
	mut a := [3, 1, 2]
	a.sort_with_compare(fn [d] (x &int, y &int) int {
		return d[*x] - d[*y]
	})
}

fn run(name string, f fn ()) {
	before := live()
	for _ in 0 .. 200 {
		f()
	}
	println('${name}: +${live() - before} MB')
}

fn main() {
	run('local, called', local)
	run('passed to a function', passed)
	run('sort_with_compare', comparator)
}
```

**Expected Behavior**

About 0 MB for the three cases.

**Current Behavior**

```
local, called: +1 MB
passed to a function: +200 MB
sort_with_compare: +200 MB
```

**Possible Solution**

Release the closure after the call when the callee does not keep it, at least for `sort_with_compare`. Otherwise, say in the "Closures" section of the documentation that such closures live until the process ends, and mention `closure.new_lifetime()`: I did not find it in `doc/docs.md`.

**V version:** V 0.5.3 08fef76 (also V 0.5.3 f49c872)

**Environment details:** see the block at the end of this file

---

## Environment block (from `v doctor`, paths and personal data removed)

```
|V full version      |V 0.5.3 08fef76
|OS                  |macos, macOS, 27.0.1, 26A434
|Processor           |10 cpus, 64bit, little endian, Apple M5
|cc version          |Apple clang version 21.0.0 (clang-2100.4.1.1)
|clang version       |Apple clang version 21.0.0 (clang-2100.4.1.1)
|tcc version         |tcc version 0.9.28rc 2026-11-18 HEAD@0f004a08* (AArch64 Darwin)
|emcc version        |N/A
|glibc version       |N/A
```

---

## Do not report

### Already fixed on master

| Problem | Evidence |
|---|---|
| `-prod` calls `array__get` for each array read instead of inlining it | [#32909](https://github.com/vlang/v/issues/32909), fixed by commit `c97fade740` (#33847, 2026-12-11). Small lagged-sum loop: 1,268 ms on 0.5.3, 259 ms on master, both plain `-prod` |
| The same with `-shared -prod` | On 0.5.3 the exported loop has two calls to `array__get`; on master none. Read in the machine code, not timed |
| Slot 0 of each later closure page is never released | Commit `a9c119a226` (#34415, 2026-12-16). Seen in the source and the commit; the repro was not run again |
| Struct field named `now` with `net.http` and `-cc clang`: C compile error | Reproduced on 0.5.3; the same program compiles on master |

### Documented or intended

| Behaviour | Why it is not a bug |
|---|---|
| A file with `_d_` in its name is skipped | Documented: `_d_flag.v` files are compiled only with `-d flag`. Real drawback: `a_d_b.v` is dropped without a message, so the error is "unknown function" |
| `${2.5:.0f}` is `3` and C gives `2` | `strconv` documents "half up" |
| `-gc vgc` stops with "more than 64 threads allocate at the same time" | A fixed limit in the source, with a clear message. 100 threads reproduce it on both versions, not at every run. Could be a feature request |
| Memory freed by the GC still counts in the process | Normal for the Boehm GC: it keeps the pages |

### Not reproduced

| Crash seen earlier | What was tried |
|---|---|
| "thread_suspend failed" when a V plugin is opened on another thread | A small host with 4 allocating threads opened the plugin on a fifth: 5 runs on each version, no crash |
| "Too many retries in GC_alloc_large" | 200 arrays of 40 MB with `GC_FREE_SPACE_DIVISOR=6`: no crash on master (0.5.3 not tried). It was first seen when the machine was out of memory |

## Not checked

- Linux and Windows: everything was run on one Mac (arm64).
- `-nocache` was not used and the language benchmark was not timed again, as asked. The affected benchmark program was only compiled:
  on master it no longer links the cached objects.
- The nine commits added to master after `08fef76` were listed, not built. They do not touch the files named in the fixes for issues 2 and 5.
- Existing issues were searched by keyword in the public GitHub API. Discussions had only one web search. Look once more before posting.
- V's own test suite was not run with the two one-line fixes.
