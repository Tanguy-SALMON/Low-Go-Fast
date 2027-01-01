#!/bin/bash
# 3 rounds of each binary at 1 and 8 threads, with peak memory.
cd ~/BenchLanguages/brr || exit 1
for r in 1 2 3; do for t in 1 8; do for b in c-O3 stock brr-cranelift-0 brr-cranelift-3 brr-llvm-3; do
  other=$(ps -Ao pcpu= -r | head -1 | tr -d " ")
  /usr/bin/time -l ./$b data out.txt $t 16 >run.txt 2>time.txt || { echo "$b FAILED"; cat time.txt; continue; }
  cmp -s out.txt expected/step16.txt && ok=identical || ok=DIFFERENT
  c=$(cat run.txt time.txt | grep -o 'compute_s=[0-9.]*' | cut -d= -f2); awk -v c=$c -v b=$b -v t=$t -v r=$r -v ok=$ok -v o="$other" '/ real /{s=$1} /maximum resident/{m=$1} END{print b,t,r,c,s,m,ok,o}' time.txt
done; done; done
