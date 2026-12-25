TITLE (paste in the title field):
`v vet -p` reports "The documentation seems incomplete" for every private function with a correct one-line comment

BODY (paste everything below this line):
----------------------------------------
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
