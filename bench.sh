#!/bin/bash
# LangBench: timed clean builds on this Mac, timed runs on the bench Mac (ssh host m1), one process at a time.
#
#   ./bench.sh                 all steps: build, push, run on the bench Mac, pull, summary
#   ./bench.sh build           3 clean builds of every language and level, empty compiler caches; staged in out/bench/bin
#   CACHES=warm ./bench.sh build    the same with the compilers' own caches kept (builds-warm.tsv)
#   ./bench.sh push            copy binaries, libraries, data, expected and this script to $REMOTE:~/BenchLanguages
#   ./bench.sh start           start the runs on the bench Mac, detached (survives a lost ssh connection)
#   ./bench.sh pull            copy the results back into out/bench
#   ./bench.sh summary         print the tables from the saved rows
#   ./bench.sh run             the timed runs, on the machine where it is typed (this is what `start` launches)
#
# LANGS="c rust" LEVELS="light" limit any step. THREADS=8 is the multi-thread count, STEP=16 the grid step.
# Rows go to out/bench/builds.tsv and out/bench/runs.tsv, logs next to them. Works with macOS bash 3.2.
set -u
ROOT="$(cd "$(dirname "$0")" && pwd)"
OUT="$ROOT/out/bench"
REMOTE="${REMOTE:-m1}"
STEP="${STEP:-16}"
THREADS="${THREADS:-8}"
LIMIT=900          # seconds before a run is stopped and reported as STOPPED
SHORT=10           # a 1-thread run under this many seconds is done 3 times (light is always done 3 times)
LANGS="${LANGS:-v go rust c objc swift zig nim lisp blood}"
LEVELS="${LEVELS:-none light}"
BUILDS="$OUT/builds${CACHES:+-$CACHES}.tsv"
RUNS="$OUT/runs.tsv"
export SBCL_HOME="$HOME/.local/sbcl/lib/sbcl"
unset BLOOD_THREADS GOFLAGS GOMAXPROCS GOGC RUSTFLAGS CARGO_TARGET_DIR VFLAGS CFLAGS SDKROOT

now() { perl -MTime::HiRes=time -e 'printf "%.3f", time'; }
minus() { perl -e 'printf "%.3f", $ARGV[0]-$ARGV[1]' "$1" "$2"; }
load1() { sysctl -n vm.loadavg | awk '{print $2}'; }
say() { printf '%s %s\n' "$(date +%H:%M:%S)" "$*" | tee -a "$OUT/$LOG"; }
state() { # what the machine is doing, for the before and after record
  echo "== $1 $(date '+%Y-%m-%d %H:%M:%S')"; uptime; pmset -g batt | head -2; pmset -g | grep lowpowermode; pmset -g therm
  sysctl vm.swapusage; vm_stat | head -8; top -l 2 -n 0 -s 2 | grep -E 'PhysMem|CPU usage' | tail -2
  ps axo pcpu,comm -r | head -6
}

product() { # language level: where its build leaves the binary
  case $1 in
    v|blood) echo "$ROOT/$1/bin/langbench-$2" ;;
    go)      echo "$ROOT/go/bin/langbench-$2" ;;
    rust)    [ "$2" = none ] && echo "$ROOT/rust/target/debug/langbench" || echo "$ROOT/rust/target/light/langbench" ;;
    c|objc|nim) echo "$ROOT/$1/build/$2/langbench" ;;
    swift)   [ "$2" = none ] && echo "$ROOT/swift/.build/debug/langbench" || echo "$ROOT/swift/.build/release/langbench" ;;
    zig)     echo "$ROOT/zig/zig-out/$2/bin/langbench" ;;
    lisp)    echo "$ROOT/out/lisp-$2/langbench" ;;
  esac
}

# Compilers that keep compiled objects outside the project get their cache in out/bench/cache, emptied before every
# timed build: V, Go, Zig, Blood (their standard library is then compiled too). CACHES=warm keeps those caches, so only
# the project is rebuilt (V keeps project objects in the same cache: its warm time means "nothing to do").
CACHE="$OUT/cache"
export VTMP="$CACHE/v/tmp" VCACHE="$CACHE/v/thirdparty" V3CACHE="$CACHE/v/modules" GOCACHE="$CACHE/go"
export ZIG_GLOBAL_CACHE_DIR="$CACHE/zig" BLOOD_CACHE_DIR="$CACHE/blood"

# Removes the build products of one level.
clean() { # language level
  if [ "${CACHES:-cold}" = cold ]; then rm -rf "$CACHE/$1"; fi
  mkdir -p "$CACHE/v/tmp" "$CACHE/v/thirdparty" "$CACHE/blood"
  case $1 in
    v|blood) rm -f "$ROOT/$1/bin/langbench-$2"; [ "$1" = blood ] && rm -rf "$ROOT/blood/.blood" ;;
    go)      rm -f "$ROOT/go/bin/langbench-$2" ;;
    rust)    [ "$2" = none ] && rm -rf "$ROOT/rust/target/debug" || rm -rf "$ROOT/rust/target/light" ;;
    c|objc)  rm -rf "$ROOT/$1/build/$2" ;;
    swift)   rm -rf "$ROOT/swift/.build" ;;
    zig)     rm -rf "$ROOT/zig/zig-out/$2" "$ROOT/zig/.zig-cache" ;;
    nim)     rm -rf "$ROOT/nim/build/$2" "$ROOT/nim/build/cache/$2" ;;
    lisp)    rm -rf "$ROOT/out/lisp-$2" ;;
  esac
  return 0
}

build() { # language level
  cd "$ROOT/$1" || return 1
  case $1-$2 in
    v-none)      mkdir -p bin && v -o bin/langbench-none . ;;
    v-light)     mkdir -p bin && v -cc clang -O1 -d build_label=light -o bin/langbench-light . ;;
    go-none)     go build -gcflags='all=-N -l' -ldflags='-X main.buildLabel=none' -o bin/langbench-none ./cmd/langbench ;;
    go-light)    go build -o bin/langbench-light ./cmd/langbench ;;
    rust-none)   "$HOME/.cargo/bin/cargo" build ;;
    rust-light)  "$HOME/.cargo/bin/cargo" build --profile light ;;
    c-*|objc-*)  make "$2" ;;
    swift-none)  swift build -c debug ;;
    swift-light) swift build -c release ;;
    # Zig alone builds for the CPU it runs on; apple_m1 is what clang, Rust and Swift target by default.
    zig-none)    "$HOME/.local/zig/zig" build -Dcpu=apple_m1 -Doptimize=debug --prefix zig-out/none ;;
    zig-light)   "$HOME/.local/zig/zig" build -Dcpu=apple_m1 -Doptimize=safe --prefix zig-out/light ;;
    nim-none)    "$HOME/.local/nim/bin/nim" c --nimcache:build/cache/none -o:build/none/langbench src/langbench.nim ;;
    nim-light)   "$HOME/.local/nim/bin/nim" c -d:release --nimcache:build/cache/light -o:build/light/langbench src/langbench.nim ;;
    lisp-*)      "$HOME/.local/sbcl/bin/sbcl" --dynamic-space-size 16GB --script build.lisp "$2" ;;
    blood-none)  mkdir -p bin && "$HOME/.blood/bin/blood" build langbench.main --dev -o bin/langbench-none ;;
    blood-light) mkdir -p bin && "$HOME/.blood/bin/blood" build langbench.light.main --opt 1 -o bin/langbench-light ;;
  esac
}

versions() {
  v version; go version; "$HOME/.cargo/bin/rustc" --version; clang --version | head -1
  swift --version 2>&1 | head -1; echo "zig $("$HOME/.local/zig/zig" version)"
  "$HOME/.local/nim/bin/nim" --version | head -1; "$HOME/.local/sbcl/bin/sbcl" --version
  "$HOME/.blood/bin/blood" --version
}

build_all() {
  local lang level rep t0 secs rc bin stage load
  LOG="build${CACHES:+-$CACHES}.log"
  mkdir -p "$OUT/bin" "$OUT/lib"; : >"$OUT/$LOG"
  printf 'language\tlevel\trep\tbuild_s\tsize_bytes\tstatus\tload1_before\n' >"$BUILDS"
  versions >"$OUT/versions.txt" 2>&1
  state "before builds" >"$OUT/build-machine.txt" 2>&1
  for rep in 1 2 3; do for lang in $LANGS; do for level in $LEVELS; do
    clean $lang $level
    bin="$(product $lang $level)"; stage="$OUT/bin/$lang-$level"; load="$(load1)"
    t0=$(now)
    ( build $lang $level ) >"$OUT/$lang-$level.build.log" 2>&1; rc=$?
    secs=$(minus "$(now)" "$t0")
    if [ $rc -ne 0 ] || [ ! -x "$bin" ]; then
      printf '%s\t%s\t%s\t%s\t-\tFAILED\t%s\n' $lang $level $rep "$secs" "$load" >>"$BUILDS"; say "$lang-$level BUILD FAILED ($rc)"; continue
    fi
    rm -f "$stage"; cp -L "$bin" "$stage"     # staged under its own name: the next clean may remove the original
    printf '%s\t%s\t%s\t%s\t%s\tok\t%s\n' $lang $level $rep "$secs" "$(stat -f %z "$bin")" "$load" >>"$BUILDS"
    say "$lang-$level rep=$rep build=$secs load=$load"
  done; done; done
  state "after builds" >>"$OUT/build-machine.txt" 2>&1
  for bin in "$OUT"/bin/*; do otool -L "$bin"; done >"$OUT/dependencies.txt"
  # The two libraries that are not part of macOS: V's collector (none build) and zstd (SBCL runtime).
  cp -fL "$HOME/v/thirdparty/tcc/lib/libgc.dylib" /opt/homebrew/opt/zstd/lib/libzstd.1.dylib "$OUT/lib/"
}

push() {
  ssh "$REMOTE" 'mkdir -p ~/BenchLanguages/out/bench'
  rsync -a "$ROOT/data" "$ROOT/expected" "$ROOT/bench.sh" "$REMOTE:BenchLanguages/"
  rsync -a --delete "$OUT/bin" "$OUT/lib" "$REMOTE:BenchLanguages/out/bench/"
}

field() { sed -n "s/.*$2=\([^ ]*\).*/\1/p" "$1" | tail -1; }

run() { # language level threads repetition; adds one row and sets WALL
  local tag="$1-$2-t$3-r$4" bin="$OUT/bin/$1-$2" file="$OUT/$1-$2-t$3-r$4" rc same t0 pid watch load
  rm -f "$file.txt" "$file.stopped"
  sleep 1
  load="$(load1)"
  t0=$(now)
  # env sits after time because macOS strips DYLD_ variables from its own programs; it then becomes the binary.
  /usr/bin/time -l /usr/bin/env DYLD_LIBRARY_PATH="$OUT/lib" "$bin" "$ROOT/data" "$file.txt" "$3" "$STEP" \
    >"$file.stdout" 2>"$file.time" &
  pid=$!
  ( s=0; while [ $s -lt $LIMIT ]; do sleep 5; s=$((s+5)); kill -0 $pid 2>/dev/null || exit 0; done
    touch "$file.stopped"; pkill -KILL -P $pid ) >/dev/null 2>&1 &
  watch=$!
  wait $pid; rc=$?
  WALL=$(minus "$(now)" "$t0")
  kill $watch 2>/dev/null; wait $watch 2>/dev/null
  if [ -f "$file.stopped" ]; then same=STOPPED
  elif [ $rc -ne 0 ]; then same="EXIT$rc"
  elif cmp -s "$file.txt" "$ROOT/expected/step$STEP.txt"; then same=yes
  else same=NO; fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$WALL" \
    "$(field "$file.stdout" load_s)" "$(field "$file.stdout" compute_s)" "$(field "$file.stdout" write_s)" \
    "$(awk '/ real .* user .* sys/{print $3+$5}' "$file.time")" \
    "$(awk '/maximum resident set size/{print $1}' "$file.time")" "$same" "$load" >>"$RUNS"
  say "$tag wall=$WALL compute=$(field "$file.stdout" compute_s) identical=$same load=$load"
}

# Repetitions are spread over three rounds, so a short disturbance cannot hit all the runs of one language.
run_all() {
  local rep lang level
  LOG=run.log
  mkdir -p "$OUT"; : >"$OUT/$LOG"; rm -f "$OUT/long.txt" "$OUT/finished"; touch "$OUT/long.txt"
  if ! pmset -g batt | grep -q "AC Power"; then echo "On battery power: plug in." >&2; exit 3; fi
  ( cd "$ROOT/data" && shasum -a 256 -c SHA256SUMS ) >"$OUT/checksums.log" || { echo "data checksum mismatch" >&2; exit 1; }
  printf 'language\tlevel\tthreads\trep\twall_s\tload_s\tcompute_s\twrite_s\tcpu_s\tpeak_bytes\tidentical\tload1_before\n' >"$RUNS"
  { sysctl hw.model machdep.cpu.brand_string hw.memsize hw.ncpu; sw_vers; state "before runs"; } >"$OUT/run-machine.txt" 2>&1
  # Untimed first launch at a tiny grid: macOS checks a new binary once, and this shows a missing library early.
  for lang in $LANGS; do for level in $LEVELS; do
    env DYLD_LIBRARY_PATH="$OUT/lib" "$OUT/bin/$lang-$level" "$ROOT/data" "$OUT/warmup.txt" 1 2304 >"$OUT/warmup.log" 2>&1 \
      && say "warm-up $lang-$level ok" || say "warm-up $lang-$level FAILED ($?): $(head -3 "$OUT/warmup.log" | tr '\n' ' ')"
  done; done
  for rep in 1 2 3; do for lang in $LANGS; do for level in $LEVELS; do
    if ! grep -q "^$lang-$level$" "$OUT/long.txt"; then
      run $lang $level 1 $rep
      if [ $level = none ] && perl -e 'exit !($ARGV[0] >= $ARGV[1])' "$WALL" $SHORT; then echo "$lang-$level" >>"$OUT/long.txt"; fi
    fi
    run $lang $level $THREADS $rep
  done; done; done
  state "after runs" >>"$OUT/run-machine.txt" 2>&1
  touch "$OUT/finished"; say finished
}

summary() {
  echo "language level | build_s size_bytes | 1 thread: runs wall compute (min-max) | $THREADS threads: runs wall compute (min-max) | peak MB 1T ${THREADS}T | identical"
  awk -F'\t' -v T="$THREADS" '
    function sorted(k,  i,j,x){delete a; n=split(v[k],a," "); for(i=2;i<=n;i++){x=a[i]+0;for(j=i-1;j>0&&a[j]+0>x;j--)a[j+1]=a[j];a[j+1]=x}}
    function med(k){sorted(k); if(!n)return "-"; return n%2?a[(n+1)/2]:(a[n/2]+a[n/2+1])/2}
    function span(k){sorted(k); return n?a[1]"-"a[n]:"-"}
    FNR==1{next}
    FILENAME==ARGV[1]{k=$1" "$2; b[k]=$5; v[k,"b"]=v[k,"b"]" "$4; if(!(k in s)){s[k]=1;o[++m]=k}; next}
    {k=$1" "$2;c[k,$3]++;v[k,"w",$3]=v[k,"w",$3]" "$5;v[k,"c",$3]=v[k,"c",$3]" "$7
     if($10>p[k,$3])p[k,$3]=$10; if($11!="yes")bad[k]=bad[k]" "$11}
    END{for(i=1;i<=m;i++){k=o[i];printf "%s | %s %s | %d %s %s (%s) | %d %s %s (%s) | %.1f %.1f | %s\n",k,med(k SUBSEP "b"),b[k],
      c[k,1],med(k SUBSEP "w" SUBSEP 1),med(k SUBSEP "c" SUBSEP 1),span(k SUBSEP "c" SUBSEP 1),
      c[k,T],med(k SUBSEP "w" SUBSEP T),med(k SUBSEP "c" SUBSEP T),span(k SUBSEP "c" SUBSEP T),
      p[k,1]/1048576,p[k,T]/1048576,(k in bad)?bad[k]:"yes"}}' "$BUILDS" "$RUNS"
}

start() {
  ssh "$REMOTE" "cd ~/BenchLanguages && rm -f out/bench/finished && LANGS='$LANGS' LEVELS='$LEVELS' THREADS=$THREADS STEP=$STEP nohup ./bench.sh run >out/bench/run.out 2>&1 </dev/null &"
}
pull() { rsync -a --exclude bin --exclude lib "$REMOTE:BenchLanguages/out/bench/" "$OUT/"; }

case "${1:-all}" in
  build) build_all ;;
  push) push ;;
  start) start ;;
  run) run_all ;;
  pull) pull ;;
  summary) summary ;;
  all) build_all; push; start; until ssh "$REMOTE" 'test -f ~/BenchLanguages/out/bench/finished'; do sleep 30; done; pull; summary ;;
  *) echo "usage: ./bench.sh [build|push|start|run|pull|summary]" >&2; exit 2 ;;
esac
