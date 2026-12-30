# Kujo, second version (not ranked)

A faster rewrite of [../kujo/](../kujo/), same rules (../SPEC.md). The ranked Kujo figure stays the first version.

```sh
cd kujo-v2
kujo run --jit --scheduler-no-timeout main.kujo -- ../data ../out.txt 8 16
cmp ../out.txt ../expected/step16.txt
```

Apple M1, Kujo 1.11.0, median of 3: **103.6 s** on 1 thread, **23.1 s** on 8 threads (ranked version: 3399 s and 899 s). Peak memory about 600 MB and 1.4 to 1.9 GB.

Read with care:
- Against the first version merged into one file (922 s), the gain is 9x, not 33x.
- `--jit` is experimental, according to Kujo's own help. Without it, 8 threads take 174 s (one run).
- `slope` handles 8 bars per pass and `highest`/`lowest` handle 6. The other ranked programs do one; this loop tiling is worth about 2x.
- EMA, ATR and RSI are computed inside the simulation loop, not stored as arrays.
- Output checked identical on the real data at steps 1, 16, 37 and 256, and against the C program on synthetic data.
