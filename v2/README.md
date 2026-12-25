# LangBench in V

The backtest of [`../SPEC.md`](../SPEC.md), written with the V standard library only (V 0.5.3).

```bash
v -o bin/langbench-default .        # default build
v -prod -o bin/langbench-prod .     # production build
v test .
v fmt -diff . && v vet -W .

bin/langbench-prod ../data ../out/v2.txt 10 16 && cmp ../out/v2.txt ../expected/step16.txt
```

Usage: `langbench <data_dir> <out_file> <threads> [step]`. The build label printed is `default` or `prod`.

| File | SPEC section |
|---|---|
| `main.v` | 1 command line, 9 timing |
| `candles.v` | 3 loading and exact decimal parsing |
| `indicators.v` | 4 indicators |
| `simulation.v` | 5 simulation |
| `grid.v` | 6 settings and step |
| `runner.v` | 6 work per unit, 7 threads |
| `hash.v`, `output.v` | 8 hash, formatting, results file, summary |

## Choices

- **Two plain builds.** No other compiler flag, no `#flag`, no `unsafe`, no attribute that removes bounds checks or changes
  optimisation. The only attribute is `@[heap]` on the job shared by the threads.
- **No fused multiply-add.** Every product is stored in its own variable before it is added. The C compiler used by `-prod` (clang)
  only fuses inside one expression by default, so both builds give the same bytes. Keep it that way when editing a formula.
- **Same work as the SPEC.** Each unit recomputes all its indicators; only the arrays are reused, one set per worker.
- **Threads.** Workers take the next unit from an atomic counter and write it to its own slot. With 1 thread nothing is spawned.
- **Where the time goes.** With V 0.5.3 `-prod`, each `array[i]` read is a call to `array.get` that is not inlined: the cached builtin modules are built without
  `-flto` (only the program's own C unit has it). The cost is mainly that call, not only the bounds check. V master `e4c91e9` with plain `-prod` gives 4.69 s
  against 17.35 s for 0.5.3 (M1, 1 thread, step 16; `../results.json`, session `v_fix`).
