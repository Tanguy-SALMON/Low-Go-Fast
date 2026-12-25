TITLE (paste in the title field):
Capturing closures passed directly to a function or to `sort_with_compare` are never released (follow-up of #27445)

BODY (paste everything below this line):
----------------------------------------
**Describe the bug**

A capturing closure used only as a call argument stays in the global closure table with everything it captured, although nothing can reach it after the call. In a long-running program, a comparator that captures data keeps that data at every sort.

**Also affected** (about one captured buffer lost per call, on f49c872 and e4c91e9)

- `sorted_with_compare`, `arrays.fold`, `arrays.reduce`
- a method value passed as an argument (`call(b.size)`)
- a closure kept in a local, then passed to a function or never used
- a closure stored in an array or a map, even after `clear()`
- `spawn` of a closure kept in a local

Released correctly: a closure kept in a local and only called, a literal called at once, `.map`, `.filter`, `.any`.

**Reproduction Steps**

```v
fn live() u64 {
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

Workarounds that work today:

1. Do not capture: pass the data as an ordinary argument to a non-capturing function.
2. Create the closure inside a `closure.Lifetime` frame, then dispose it:

```v ignore
import builtin.closure

fn comparator() {
	d := []int{len: 125_000, init: index}
	mut lt := closure.new_lifetime()
	lt.frame(fn [d] () {
		mut a := [3, 1, 2]
		a.sort_with_compare(fn [d] (x &int, y &int) int {
			return d[*x] - d[*y]
		})
	}) or { panic(err) }
	lt.dispose() or { panic(err) }
}
```

Keeping the closure in a local variable does not help if it is then passed to a function.

The fix in V:

Release the closure after the call when the callee does not keep it, at least for `sort_with_compare`. Otherwise, say in the "Closures" section of the documentation that such closures live until the process ends, and mention `closure.new_lifetime()`: I did not find it in `doc/docs.md`.

**V version:** V 0.5.3 e4c91e9 (also 08fef76 and f49c872)

**Environment details (`v doctor`)**

```
|V full version      |V 0.5.3 e4c91e9
|OS                  |macos, macOS, 27.2, 26B5101f
|Processor           |8 cpus, 64bit, little endian, Apple M1
|cc version          |Apple clang version 21.0.0 (clang-2100.3.34.2)
|clang version       |Apple clang version 21.0.0 (clang-2100.3.34.2)
|tcc version         |tcc version 0.9.28rc 2026-11-18 HEAD@0f004a08* (AArch64 Darwin)
|emcc version        |N/A
|glibc version       |N/A
```
