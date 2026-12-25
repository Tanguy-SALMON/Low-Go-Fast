TITLE (paste in the title field):
`-live`: creating a capturing closure inside a `@[live]` function panics with "division by zero" in `closure_alloc` (endless loop with clang)

BODY (paste everything below this line):
----------------------------------------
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
