TITLE (paste in the title field):
`${x:.Nf}` rounds the shortest decimal text, not the exact value: `${5e-7:.6f}` is `0.000001`, `strconv.format_fl` gives `0.000000`

BODY (paste everything below this line):
----------------------------------------
**Describe the bug**

`${x:.6f}` and `strconv.format_fl` give different results for the same `f64`.

**In simple words**

`format_fl` means "write this number with a fixed count of digits after the point". We ask for 6 digits.

The computer cannot store `0.0000005` exactly. What it really stores is a tiny bit **smaller**:

```
you type:        0.0000005
computer keeps:  0.000000499999999999999977...
```

To keep 6 digits, you look at what comes after the 6th one. If it is half or more, you round up. If it is less than half, you round down.

- `strconv.format_fl` looks at the number the computer really keeps. `4999...` is **less** than half, so it rounds down: `0.000000`. This is what the documentation promises ("formats the exact f64 value").
- `${x:.6f}` first shortens the number back to `0.0000005`. Now it looks like **exactly** half, so it rounds up: `0.000001`.

Same number, same count of digits, two different answers.

**It is not the C library**

C prints the correct result. The same number, with the same precision:

| Who prints `5e-7` with 6 digits | Result | |
|---|---|---|
| C `printf`, pure C program | `0.000000` | correct |
| C `printf`, called from V (in the reproduction below) | `0.000000` | correct |
| `strconv.format_fl` | `0.000000` | correct |
| `${x:.6f}` | `0.000001` | differs |

`0.285` shows the same: C gives `0.28`, `${0.285:.2f}` gives `0.29`.

`${x:.6f}` does not pass the number to C's `printf`. It goes through a function that V generates, `v_f64_fixed_buf` (`vlib/v/gen/c/cleanc.v`), which starts from the shortened digits `0.0000005` and rounds them up.

**Documentation**

- https://docs.vlang.io/v-types.html#string-interpolation
- https://modules.vlang.io/strconv.html#format_fl
- https://modules.vlang.io/strconv.html#buffer-formatting says interpolation keeps "its existing rounding behaviour", without saying what it is.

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

**Why the last line shows `1.3 1.2e+00`**

`1.25` is different from `5e-7`: the computer stores it exactly. So the digit to drop is a true half, and `1.2` and `1.3` are equally close. V breaks this tie in two ways:

| Format | Tie rule | Result |
|---|---|---|
| `${1.25:.1f}` (fixed) | half up | `1.3` |
| `${1.25:.1e}` (scientific) | half to even: the neighbour that ends in an even digit | `1.2e+00` |

`e+00` means "× 10⁰", so `1.2e+00` is `1.2`. C's `printf` uses half to even by default and prints `1.2` for `%.1f` too.

The documentation states half to even for `e` and `g`, but I found no rule for `f`. So `1.3` is not clearly wrong, only inconsistent with `1.2e+00`. This is a smaller point than the `5e-7` one.

**Possible Solution**

In `v_f64_fixed_buf` (`vlib/v/gen/c/cleanc.v`), round from the exact digits, as `strconv` does. If the current result is intended, please document it in "String interpolation".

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
