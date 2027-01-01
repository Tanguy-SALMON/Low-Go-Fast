#!/bin/bash
# official rustc dev builds (opt-level 0 and 3) left by claim.py, 3 rounds at 1 and 8 threads; run after claim.sh. Output: build threads round compute_s.
cd ~/BenchLanguages/brr || exit 1
for o in 0 3; do for r in 1 2 3; do for t in 1 8; do
  tg/bt-official-dev$o/debug/langbench data o.txt $t 16 | grep -o "compute_s=[0-9.]*" | sed "s/^/official-dev$o $t $r /"
  cmp -s o.txt expected/step16.txt || echo DIFFERENT
done; done; done
