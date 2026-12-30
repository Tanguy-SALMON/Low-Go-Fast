# LangBench backtest in Kujo

Kujo 1.11.0, `kujo run` (bytecode VM, default), no flags. Spec: `../SPEC.md`.

Files: `main.kujo` (command line, workers, output), `bt.kujo` (loading, indicators, simulation, formatting), `tests.kujo`.

## Run

From this folder, with the runtime at `kujo-run/bin/kujo` on the bench Mac (sources copied to `kujo-run/src/`):

    cd ~/BenchLanguages/kujo-run/src
    ../bin/kujo run main.kujo -- ../../data ../step16.out 8 16
    cmp ../step16.out ../../expected/step16.txt

Tests (formatting vectors, bits, FNV, parse, grid size, first expected row):

    ../bin/kujo run tests.kujo -- ../../data ../../expected/step16.txt

## Result

- **Step 16, 8 threads: byte-identical** to `expected/step16.txt`.
  trades=916561 wins=357100 net_bps=-9224287.544910 net_bits=c161980bf16fe7bf hash=06d48db4ec6ac6d6
- Not official timing (the M1 was busy with other jobs, load average 12 to 70): load_s 20.9, compute_s 1060.5,
  write_s 0.1, peak RSS 1.37 GB.
- One thread, full data, step 512: 35 units in 95.0 s (about 42 us per unit-bar, load_s 20.1); rows equal to the expected ones.
  Step 16 on one thread would be about 45 min (estimated, not run).
- Step 1 was not run (16 times step 16: several hours).
- Threads work: `spawn_task` runs on several cores (mini data, 1 thread 4.35 s, 8 threads 1.37 s; up to 616% CPU on
  the full run). N threads = N-1 tasks plus the main script. Kujo admits 16 tasks, so more than 17 threads are capped.
  Output was identical for 1, 8 and 20 threads on a 3,000-bar-per-symbol cut of the data (step 512).
- Every unit recomputes every indicator. Only the candles are shared.
- `build=none`: there is no build step.

## Language facts the code works around

- Float `==` uses an epsilon, so no float is compared with `==`.
- No float-to-bits builtin and no unsigned integers: the bits are rebuilt with exact `*2` / `/2`, FNV uses `wrapping_mul`.
- `s = s + a[i]` on float elements stops the VM (`SumIntMapUntilLocalInPlace`): the element goes into a local first.
- Declaring a variable inside a hot loop is much slower (about 3x on the slope loop) than declaring it once before.

## Attempt log

1. Earlier session: `main.kujo` and `bt.kujo` written with the workarounds above (the facts are recorded in the code;
   the individual failing runs of that session were not logged). Profiling script `prof.kujo` on the M1.
2. Running commands through the remote-run helper with a `cd ...; ...` string failed (`no such file or directory: ../bin/kujo`,
   `nice` covers only the first command). Fix: run a shell script file.
3. Mini data, step 512, 1 and 8 threads: identical output, 4.35 s vs 1.37 s.
4. Step 16, 8 tasks, main only awaiting: `[KUJOVM001] Scheduler timed out after 120000ms` after 139 s.
   The top-level scheduler has a 120 s deadline while the main script is suspended in `await`.
5. Made the main script a worker, written as `for n in workers - 1`: `[KUJOPARSE001] Expected '{' to start for loop
   body`. A loop iterable cannot be an expression like this; put it in a variable. The full run started with this file
   failed the same way (rc=3).
6. Main share placed after the awaits: same scheduler timeout as 4.
7. Main share first, then the awaits: step 16 finished, `cmp` identical.
8. Step 512, full data, 1 thread: rows identical. 20 threads on mini: identical. `threads=0`: usage, exit 2.
