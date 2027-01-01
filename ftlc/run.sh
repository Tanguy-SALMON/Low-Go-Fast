# C backtest: Apple clang vs FTLC, on an Apple M1; expects ./ftlc, csrc/, data/, expected/ in ~/BenchLanguages/brr
cd ~/BenchLanguages/brr || exit 1
F=(-std=c17 -ffp-contract=off -pthread -O3 -D_POSIX_C_SOURCE=200809L '-DBUILD_LABEL="light"' -Icsrc/include)
now() { perl -MTime::HiRes=time -e 'printf "%.3f", time'; }
./ftlc --version 2>/dev/null; clang --version | head -1; unset FTLC_CACHE
for r in 1 2 3; do for cc in clang ftlc; do bin=$cc; [ $cc = ftlc ] && bin=./ftlc
  s=$(now); rm -f c-$cc; $bin "${F[@]}" csrc/src/*.c -o c-$cc 2>build.err || { echo BUILD-FAILED $cc; head -5 build.err; exit 1; }; echo "build $cc $r $(perl -e "printf '%.2f', $(now)-$s")"; done; done
for r in 1 2 3 4 5; do for t in 1 8; do for cc in clang ftlc; do
  rm -f o.txt; /usr/bin/time -l ./c-$cc data o.txt $t 16 >run.txt 2>time.txt; cmp -s o.txt expected/step16.txt && ok=identical || ok=DIFFERENT
  echo "run $cc $t $r $(grep -o 'compute_s=[0-9.]*' run.txt | cut -d= -f2) $(awk '/maximum resident/{print $1}' time.txt) $ok"; done; done; done
stat -f '%N %z' c-clang c-ftlc; ps -Ao pcpu= -r | head -1
