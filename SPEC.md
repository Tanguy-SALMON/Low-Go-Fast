# LangBench strategy backtest: specification

One compute-heavy backtest, specified independently of any programming language, to be implemented from scratch in several
languages to compare speed and results. An implementation is correct when its results file is **byte-identical** to the
expected file for its `step` (section 10). Everything needed is in this document and in `data/`.

Sections: 1 CLI, 2 floating point, 3 loading, 4 indicators, 5 simulation, 6 grid and work per unit, 7 threads,
8 output, 9 timing, 10 expected results, 11 checklist.

## 1. CLI

```
<bin> <data_dir> <out_file> <threads> [step]
```

- `data_dir`: folder with the candle files (here `data/`, read-only).
- `out_file`: results file to write (overwritten).
- `threads`: integer >= 1. `1` runs every unit sequentially on the main thread; `N` runs the units on N worker threads.
  The output is the same bytes for every N.
- `step`: optional integer >= 1, default `1`. Only the settings with `sid % step == 0` are run (section 6); `1` runs them all.
- Wrong argument count (not 3 or 4), `threads < 1` or `step < 1`, or a value that is not an integer: usage message on stderr,
  exit code 2.
- No other input: no environment variable, config file or random number changes anything.

## 2. Floating point (read before writing any formula)

All real numbers are IEEE-754 binary64 (written `f64` below), default rounding (round to nearest, ties to even).

1. **Only these operations**: `+ - * /`, comparisons (`< <= > >= ==`), absolute value, negation, conversion of an integer
   to f64 (exact for every integer used here: all are far below 2^53). No `pow`, `exp`, `log`, `sqrt`, `min`/`max`
   library calls on floats (write the comparison), no decimal-parsing library (section 3), no float formatting library
   unless it meets section 8.4.
2. **Every formula is written as a sequence of steps; each step is one operation rounded to f64.** The formulas below are
   given in that form (`p = a * b`, then `q = p + c`). Do not merge, reorder or reassociate them. Sums run in the order
   stated, starting from `0.0`.
3. **No fused multiply-add (FMA), no contraction, no fast-math, no extended precision.** Every product is rounded to f64 on
   its own before it is used in an addition or subtraction. A fused `a*b + c` rounds once instead of twice and changes the
   last bits, so the results file is no longer byte-identical. A compiler or runtime may fuse operations without being
   asked, inside one expression or across statements: make sure that yours does not, in every build you deliver.
4. Integer overflow: hashes use unsigned 64-bit wrap-around multiplication (section 8.3); all other integers fit in 32 bits.

## 3. Loading the candles

- Files: every regular file in `data_dir` whose name ends in `.csv`, sorted by file name in byte order
  (here: `ADAUSDT, BNBUSDT, BTCUSDT, DOGEUSDT, ETHUSDT, SOLUSDT, XRPUSDT`). The symbol is the file name without `.csv`.
  Symbol index `k` = position in that sorted list (0-based). Other files (e.g. `SHA256SUMS`) are ignored.
- Format: no header; one candle per line, lines end in `\n` (accept and strip a `\r` before it); exactly 6 comma-separated
  fields `ts,open,high,low,close,volume`. Empty lines are skipped (the files have none; the last line ends in `\n`).
- `ts`: signed decimal integer (Unix seconds). Timestamps must be strictly increasing within a file.
- `open, high, low, close`: decimal `[-]digits[.digits]`, at most 15 significant digits in total, no exponent.
  **Parse exactly**: read the digits as an integer `m` (ignore the dot) and count the digits after the dot as `k`; the value is
  `f64(m) / 10^k` with `10^k` an exact f64 constant (`1.0, 10.0, ..., 1e15`), one IEEE division (skip the division when
  `k = 0`); negate if there was a `-`. This equals the correctly rounded value of the decimal. (The data has at most 7
  digits per number.)
- `volume`: must be present and non-empty; it is not parsed and not used.
- Any violation (wrong field count, a bad character, a non-increasing timestamp): stop with an error. Never fill, skip,
  repair or invent a candle. Bar index `i` = 0-based line position among the candles of that file. Gaps in time are not
  filled: indicators run over consecutive bars as stored.
- Data identity: `data/SHA256SUMS`; total 453,386 candles.

## 4. Indicators

Notation for one symbol: `O[i], H[i], L[i], C[i]`, `i = 0 .. N-1`. Each indicator is an array of N values; entries before
the indicator's first valid index are never read (section 5 starts later). Integer periods are converted with `f64(n)`.

### 4.1 EMA(n) of closes (periods `fast` and `slow`)
- Seed: `s = 0.0; for i in 0..n-1: s = s + C[i]`; `E[n-1] = s / f64(n)`.
- `alpha = 2.0 / f64(n + 1)` (one division).
- For `i = n .. N-1`: `d = C[i] - E[i-1]`; `m = alpha * d`; `E[i] = E[i-1] + m`.
- First valid index: `n - 1`.

### 4.2 Wilder ATR(14) (period fixed at `atr_n = 14`)
- True range for `i >= 1`: `r = H[i] - L[i]`; `a = |H[i] - C[i-1]|`; `b = |L[i] - C[i-1]|`; `TR[i] = max(r, a, b)`
  (largest of the three; ties do not matter, the values are equal).
- Seed: `s = 0.0; for i in 1..14: s = s + TR[i]`; `A[14] = s / 14.0`.
- For `i = 15 .. N-1`: `p = A[i-1] * 13.0`; `q = p + TR[i]`; `A[i] = q / 14.0`.
- First valid index: 14.

### 4.3 Wilder RSI(n) of closes (`n = rsi_n`)
- Change for `i >= 1`: `d = C[i] - C[i-1]`; gain `g = d` if `d > 0.0` else `0.0`; loss `l = -d` if `d < 0.0` else `0.0`.
- Seed: `sg = 0.0, sl = 0.0; for i in 1..n: sg = sg + g[i]; sl = sl + l[i]`.
  `AG = sg / f64(n)`, `AL = sl / f64(n)`; `R[n] = rsi(AG, AL)`.
- For `i = n+1 .. N-1`: `pg = AG * f64(n-1)`; `qg = pg + g[i]`; `AG = qg / f64(n)`; same for `AL` with `l[i]`;
  `R[i] = rsi(AG, AL)`.
- `rsi(ag, al)`: `al == 0.0 and ag == 0.0` gives `50.0`; `al == 0.0 and ag != 0.0` gives `100.0`; otherwise `rs = ag / al`; `d = 1.0 + rs`; `f = 100.0 / d`; result `100.0 - f`.
- First valid index: `n`.

### 4.4 Linear-regression slope (`len = slope_len`), in bps of the close per bar
- Weights: `half = f64(len - 1) / 2.0`; `w[j] = f64(j) - half` for `j = 0 .. len-1` (exact half-integers).
- `sxx = f64(len * (len*len - 1)) / 12.0` (integer product first, then one conversion and one division).
- For `i = len-1 .. N-1`: `base = i - len + 1`; `acc = 0.0; for j in 0..len-1: p = w[j] * C[base + j]; acc = acc + p`
  (oldest bar first); `s = acc / sxx`; `a = s / C[i]`; `S[i] = a * 10000.0`.
- **Computed directly, O(len) per bar.** No rolling sums (they would change the last bits and the load).
- First valid index: `len - 1`.

### 4.5 Breakout channel (`b = brk`): previous `b` bars, bar `i` excluded
- For `i = b .. N-1`: `HH[i] = max(H[i-b .. i-1])`, `LL[i] = min(L[i-b .. i-1])`.
- **Computed directly, O(b) per bar** (scan `b` bars for each `i`; no monotonic deque, so the load is the same everywhere).
  The values are exact whatever the scan order.
- First valid index: `b`.

## 5. Simulation (one symbol, one setting)

Parameters from the setting (section 6): `smin = f64(slope_min_c) / 100.0`, `rsi_hi_f = f64(rsi_hi)`,
`rsi_lo_f = f64(100 - rsi_hi)`, `ks = f64(kstop_t) / 10.0`, `kt = f64(ktgt_t) / 10.0`, `hold` (integer).

Warm-up: `warm = max(slow - 1, fast - 1, 14, rsi_n, slope_len - 1, brk)` (integers). With this grid `warm = slow - 1`.

State: `side` (0 flat, 1 long, -1 short), `ei` (bar index of the entry fill), `entry`, `stop`, `target` (f64).
Accumulators: `trades = 0`, `wins = 0`, `net = 0.0`, `hash = FNV offset` (section 8.3).

For `t = 0 .. N-1`, in this order:

**Step 1, manage an open position on bar t** (only if `side != 0`; the position was filled at `O[ei]`, `ei <= t`).
Check in this order and take the first that applies; the exit price `px` is:

| # | Long (`side = 1`) | Short (`side = -1`) | px |
|---|---|---|---|
| 1 stop gap | `O[t] <= stop` | `O[t] >= stop` | `O[t]` |
| 2 stop touch | `L[t] <= stop` | `H[t] >= stop` | `stop` |
| 3 target gap | `O[t] >= target` | `O[t] <= target` | `O[t]` |
| 4 target touch | `H[t] >= target` | `L[t] <= target` | `target` |
| 5 time or end | `t - ei + 1 >= hold` or `t == N-1` | same | `C[t]` |

The stop is checked before the target, so a bar that touches both exits at the stop (pessimistic). On the entry bar
(`t = ei`) `O[t] = entry`, so rows 1 and 3 cannot fire (`stop < entry < target` because ATR > 0). Rows 5: the entry bar
counts as bar 1 held, so `hold = 60` exits at the close of bar `ei + 59`.

If one row fired, book the trade:
- `d = px - entry` (long) or `d = entry - px` (short); `q = d / entry`; `g = q * 10000.0`; `n = g - 10.0`
  (10 bps = 3 bps fee + 2 bps slippage per side, two sides; costs are not applied to prices).
- `trades = trades + 1`; `wins = wins + 1` if `n > 0.0`; `net = net + n` (trade order).
- hash the trade (section 8.3) with entry index `ei`, exit index `t`, side byte `1` (long) or `2` (short).
- `side = 0`.

**Step 2, signal on the close of bar t** (only if `side == 0` after step 1, `t >= warm` and `t <= N-2`, and `A[t] > 0.0`):
- Long if `EF[t] > ES[t]` and `S[t] > smin` and `R[t] < rsi_hi_f` and `C[t] > HH[t]`.
- Else short if `EF[t] < ES[t]` and `S[t] < -smin` and `R[t] > rsi_lo_f` and `C[t] < LL[t]`.
  (`EF`, `ES` = EMA(fast), EMA(slow); `S` slope; `R` RSI; `A` ATR; all at bar t, so the decision uses bars `<= t` only.)
- On a signal: `side` = 1 or -1; `ei = t + 1`; `entry = O[t+1]`; `ds = ks * A[t]`; `dt = kt * A[t]`;
  long: `stop = entry - ds`, `target = entry + dt`; short: `stop = entry + ds`, `target = entry - dt`.

A position closed in step 1 of bar t may be followed by a new signal in step 2 of the same bar (fill at `O[t+1]`).
Step 2 never fires at `t = N-1`, and row 5 closes any position at `t = N-1`, so no position is left open.

## 6. Grid and the work per unit

Settings, generated by nested loops in this order (first list outermost, last innermost); `sid` counts from 0 in
generation order:

| # | Field | Values | Meaning |
|---|---|---|---|
| 1 | `fast` | 5, 10, 20 | EMA fast period |
| 2 | `slow` | 50, 100, 200 | EMA slow period |
| 3 | `slope_len` | 20, 40 | regression window |
| 4 | `slope_min_c` | 10, 40 | minimum slope, hundredths of a bps per bar (0.10, 0.40) |
| 5 | `brk` | 20, 40 | breakout lookback |
| 6 | `rsi_n` | 9, 14 | RSI period |
| 7 | `rsi_hi` | 70, 80 | RSI ceiling for longs (floor for shorts: 100 - rsi_hi) |
| 8 | `kstop_t` | 15, 25 | stop, tenths of ATR (1.5, 2.5) |
| 9 | `ktgt_t` | 20, 40 | target, tenths of ATR (2.0, 4.0) |
| 10 | `hold` | 60, 240 | time exit, bars held |

3 x 3 x 2 x 2 x 2 x 2 x 2 x 2 x 2 x 2 = **2,304 settings**; x 7 symbols = **16,128 units**.

Unit numbering: `u = sid * nsym + k` (`nsym` = 7, `k` = symbol index).

**Step.** With `step > 1` only the units whose setting has `sid % step == 0` are run; the others are neither computed nor
written. `sid`, the unit numbers `u` and the unit order do not change. The number of run settings is
`floor((2304 - 1) / step) + 1`; e.g. `step = 16` runs sids 0, 16, 32, ..., 2288: 144 settings, 1,008 units.

**Each run unit recomputes every indicator of section 4 from the candles** (EMA fast, EMA slow, ATR, RSI, slope, channel),
then runs section 5. Nothing is cached or shared between units except the read-only candles. (Many units have the same EMA
or slope inputs; computing them again is the point: it fixes the work at the same amount in every language. An
implementation that caches is measuring something else and must say so.)
Scratch arrays may be allocated once per worker and reused.

## 7. Threads

- `threads = 1`: all run units in increasing `u` on the main thread (no thread spawned).
- `threads = N > 1`: N workers. Any assignment of units to workers is allowed, static or dynamic. Each unit's result goes
  into its own slot of a preallocated array; the main thread waits for all workers, then writes the output in unit order.
  The output must not depend on N or on timing.

## 8. Output

### 8.1 Results file (`out_file`)
Line 1, the header, exactly:
```
sid,symbol,fast,slow,slope_len,slope_min_c,brk,rsi_n,rsi_hi,kstop_t,ktgt_t,hold,trades,wins,net_bps,net_bits,hash
```
Then one line per run unit in unit order (with `step = 1`: `u = 0 .. 16127`), every line ending in `\n` (the file ends with
`\n`):
- the 12 setting fields as decimal integers (`symbol` as text),
- `trades`, `wins` (decimal integers),
- `net_bps`: `net` formatted per 8.4,
- `net_bits`: the 64 bits of `net` as 16 lowercase hex digits, zero-padded (catches any last-bit difference),
- `hash`: the unit hash, 16 lowercase hex digits, zero-padded.

Example (first line after the header):
`0,ADAUSDT,5,50,20,10,20,9,70,15,20,60,889,378,-9375.958958,c0c24ffabf22ab9f,4c9841aff8c054e0`

### 8.2 Stdout (4 lines)
```
lang=<language> build=<build label> threads=<N>
symbols=7 bars=453386 settings=2304 units=<run units>
trades=<sum> wins=<sum> net_bps=<total net, 8.4> net_bits=<16 hex> hash=<16 hex>
load_s=<s> compute_s=<s> write_s=<s>
```
Line 1: the build label is `none` (build without optimisation) or `light` (build with light optimisation).
Line 2: `settings` is the size of the full grid, always 2304; `units` counts the run units only (16128 with `step = 1`, 1008
with `step = 16`).
Line 3 is the comparison line and covers the run units only, in unit order: `trades`, `wins` summed over units; total net
`tn = 0.0; for u in order: tn = tn + net[u]`; total hash = FNV-1a (8.3) starting from the offset, feeding each unit hash as
8 bytes little-endian.
Line 4 times are seconds with 3 decimals (any formatting; they are not compared). Lines 1 and 4 differ by design.

### 8.3 FNV-1a 64
Offset basis `14695981039346656037` (`0xcbf29ce484222325`), prime `1099511628211` (`0x100000001b3`). For each byte `x`:
`h = h XOR x; h = h * prime (mod 2^64)`. A trade feeds 17 bytes: entry index `ei` as u64 little-endian (8 bytes), exit index
`t` as u64 little-endian (8 bytes), then the side byte (`1` long, `2` short). Indices are the 0-based bar indices of the
symbol. A unit with no trade has hash `cbf29ce484222325`.

### 8.4 Formatting `net_bps` with 6 decimals
The exact binary value of the f64, **correctly rounded to 6 decimals, ties to even**, with a `-` whenever the sign bit is
set (so a small negative prints `-0.000000`). Always 6 digits after the dot, at least one before it, no exponent, no
thousands separator. The rounding is done once, on the exact binary value: rounding to an intermediate decimal first, or
multiplying by `10^6` in f64, gives wrong digits. A formatting library may be used only if it meets this rule; check it on
the test vectors.

One exact method with integers: write `|x| = m * 2^e` (`m` the integer significand); `P = m * 15625` (needs more than 64
bits); then `|x| * 10^6 = P * 2^(e+6)`. If `e + 6 < 0`, shift `P` right by `-(e+6)` bits, rounding half to even on the bits
shifted out; otherwise shift left. With the resulting integer `q`, print the sign, `q / 1000000` (integer division), `.`,
and `q % 1000000` padded with zeros to 6 digits.

Test vectors (input -> output): `0.0078125 -> 0.007812`, `-0.0078125 -> -0.007812`, `2.5e-7 -> 0.000000`,
`-2.5e-7 -> -0.000000`, `5e-7 -> 0.000000` (its binary value is just below 5e-7), `1.5e-6 -> 0.000002`,
`123.4567885 -> 123.456789`, `-0.0 -> -0.000000`, `1/3 -> 0.333333`.

## 9. Timing

- `load_s`: from the start of listing and reading the files to the end of parsing (all candles in memory).
- `compute_s`: from just before the units start (thread creation included) to the moment the last unit is done.
- `write_s`: formatting the results file and writing it.
Building the grid (2,304 small records) is outside all three. Use a monotonic clock.

## 10. Expected results

| File | Run | Lines (header included) |
|---|---|---|
| `expected/step1.txt` | `step = 1` (default, full grid) | 16,129 |
| `expected/step16.txt` | `step = 16` | 1,009 |

The results file must be byte-identical to the expected file of the same `step` (compare with `cmp`), for every thread count
and for both builds. Stdout line 3 must be identical for every thread count and both builds at the same `step`.

## 11. Checklist

- [ ] Section 2 rules hold in every build: no fused multiply-add, no contraction, no fast-math.
- [ ] Section 3 exact decimal parse; no library float parser.
- [ ] Every indicator recomputed per unit, direct O(len) slope and O(b) channel.
- [ ] Results file `cmp`-identical to `expected/step16.txt` with `step = 16` and to `expected/step1.txt` with `step = 1`,
      with `threads = 1` and `threads = 10`; stdout line 3 identical across thread counts and builds.
- [ ] Formatting test vectors of 8.4 pass.
- [ ] Report the compiler or runtime, its version and flags, and the three timings at `threads = 1` and `threads = 10`.
