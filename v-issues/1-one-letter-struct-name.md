TITLE (paste in the title field):
Copying a `mut` parameter whose struct is named `T` / `S` / `S2` reads the address of the pointer (garbage values, stack-buffer-overflow)

BODY (paste everything below this line):
----------------------------------------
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
