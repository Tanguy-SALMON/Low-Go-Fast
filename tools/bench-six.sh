#!/bin/bash
# Session of 30 December 2026: the six added languages and a C control, release (light) builds only.
# Same rules as bench.sh: 3 clean builds on this Mac, runs on the bench Mac (ssh m1) one process at a time,
# step 16, 1 and 8 threads, 3 runs each spread over 3 rounds, peak memory from /usr/bin/time -l, cmp against expected/.
#   tools/bench-six.sh build | push | start | pull | summary      (run = what start launches on the bench Mac)
# Each program is staged in out/bench-six/prog/<lang>/ with a `run` launcher that execs it, so time -l measures it.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/out/bench-six"
REMOTE="${REMOTE:-m1}" STEP=16 THREADS=8 LIMIT=1800
LANGS="${LANGS:-c ocaml moonbit typescript gleam elixir python}"
L="$HOME/.local"
export PATH="$L/otp-29.2.1/bin:$L/elixir-1.20.5/bin:$L/gleam-1.19.2:$L/node-v26.15.1-darwin-arm64/bin:$L/moonbit/bin:$HOME/.opam/5.5.2/bin:$PATH"
export MOON_HOME="$L/moonbit" OPAM_SWITCH_PREFIX="$HOME/.opam/5.5.2" DUNE_CACHE=disabled   # a clean build must not come from dune's shared cache

now() { perl -MTime::HiRes=time -e 'printf "%.3f", time'; }
minus() { perl -e 'printf "%.3f", $ARGV[0]-$ARGV[1]' "$1" "$2"; }
load1() { sysctl -n vm.loadavg | awk '{print $2}'; }
say() { printf '%s %s\n' "$(date +%H:%M:%S)" "$*" | tee -a "$OUT/$LOG"; }
state() { echo "== $1 $(date '+%Y-%m-%d %H:%M:%S')"; uptime; pmset -g batt | head -2; pmset -g | grep lowpowermode; pmset -g therm
  sysctl vm.swapusage; top -l 2 -n 0 -s 2 | grep -E 'PhysMem|CPU usage' | tail -2; ps axo pcpu,comm -r | head -8; }

clean() { case $1 in
  c) rm -rf "$ROOT/c/build/light" ;; ocaml) rm -rf "$ROOT/ocaml/_build" ;; moonbit) rm -rf "$ROOT/moonbit/_build" ;;
  typescript) rm -rf "$ROOT/typescript/dist/light" ;; gleam) rm -rf "$ROOT/gleam/build" ;; elixir) rm -rf "$ROOT/elixir/_build/prod" ;;
  python) find "$ROOT/python" -name __pycache__ -prune -exec rm -rf {} + ;; esac; }
build() { cd "$ROOT/$1" || return 1; case $1 in   # the documented release build of each (see RESULTS-DETAILS.md)
  c) make light ;;
  ocaml) dune build --profile release ./bin/main.exe ;;
  moonbit) moon build --target native --release cmd/light ;;
  typescript) ./node_modules/.bin/tsc -p tsconfig.json --outDir dist/light ;;
  gleam) gleam export erlang-shipment ;;
  elixir) MIX_ENV=prod mix release --overwrite ;;
  python) true ;;   # no build step
  esac; }
stage() { local d="$OUT/prog/$1"; rm -rf "$d"; mkdir -p "$d"; case $1 in
  c) cp "$ROOT/c/build/light/langbench" "$d/bin"; printf '#!/bin/sh\nexec "$(dirname "$0")/bin" "$@"\n' >"$d/run" ;;
  ocaml) cp "$ROOT/ocaml/_build/default/bin/main.exe" "$d/bin"; printf '#!/bin/sh\nexec "$(dirname "$0")/bin" "$@"\n' >"$d/run" ;;
  moonbit) cp "$ROOT/moonbit/_build/native/release/build/cmd/light/light.exe" "$d/bin"; printf '#!/bin/sh\nexec "$(dirname "$0")/bin" "$@"\n' >"$d/run" ;;
  typescript) mkdir -p "$d/dist" && cp -R "$ROOT/typescript/dist/light" "$d/dist/" && cp "$ROOT/typescript/package.json" "$d/"
    printf '#!/bin/sh\nexec "$HOME/.local/node-v26.15.1-darwin-arm64/bin/node" "$(dirname "$0")/dist/light/main.js" "$@"\n' >"$d/run" ;;
  gleam) mkdir -p "$d/build" && cp -R "$ROOT/gleam/build/erlang-shipment" "$d/build/"
    printf '#!/bin/sh\nPATH="$HOME/.local/otp-29.2.1/bin:$PATH" exec "$(dirname "$0")/build/erlang-shipment/entrypoint.sh" run "$@"\n' >"$d/run" ;;
  elixir) cp -R "$ROOT/elixir/_build/prod/rel/backtest" "$d/rel"
    printf '#!/bin/sh\nexec "$(dirname "$0")/rel/bin/backtest" eval "Backtest.CLI.main(System.argv())" "$@"\n' >"$d/run" ;;
  python) mkdir -p "$d/python" && rsync -a --exclude __pycache__ --exclude tests "$ROOT/python/backtest" "$d/python/"
    printf '#!/bin/sh\nPYTHONPATH="$(dirname "$0")/python" exec "$HOME/.local/python-3.15.3/bin/python3" -m backtest "$@"\n' >"$d/run" ;;
  esac; chmod +x "$d/run"; }

build_all() {
  local lang rep t0 secs rc
  LOG=build.log; mkdir -p "$OUT"; : >"$OUT/$LOG"
  printf 'language\trep\tbuild_s\tstatus\tload1_before\n' >"$OUT/builds.tsv"
  { erl -noshell -eval 'io:format("Erlang/OTP ~s erts ~s~n",[erlang:system_info(otp_release),erlang:system_info(version)]),halt().'
    elixir --version | tail -1; gleam --version; ocamlopt -version; dune --version; moon version --all; node --version
    "$ROOT/typescript/node_modules/.bin/tsc" --version; "$L/python-3.15.3/bin/python3" -VV; clang --version | head -1; } >"$OUT/versions.txt" 2>&1
  state "before builds" >"$OUT/build-machine.txt" 2>&1
  for rep in 1 2 3; do for lang in $LANGS; do
    clean $lang; local load; load=$(load1); t0=$(now)
    ( build $lang ) >"$OUT/$lang.build.log" 2>&1; rc=$?; secs=$(minus "$(now)" "$t0")
    [ $rc -eq 0 ] && st=ok || st=FAILED
    printf '%s\t%s\t%s\t%s\t%s\n' $lang $rep "$secs" $st "$load" >>"$OUT/builds.tsv"; say "$lang rep=$rep build=$secs $st load=$load"
  done; done
  state "after builds" >>"$OUT/build-machine.txt" 2>&1
  for lang in $LANGS; do stage $lang; done
  for b in "$OUT"/prog/*/bin; do echo "$b $(stat -f %z "$b")"; otool -L "$b"; done >"$OUT/binaries.txt"
}
push() { ssh "$REMOTE" 'mkdir -p ~/BenchLanguages/six/out'; rsync -a "$ROOT/data" "$ROOT/expected" "$REMOTE:BenchLanguages/six/"
  rsync -a "$0" "$REMOTE:BenchLanguages/six/bench-six.sh"; rsync -a --delete "$OUT/prog" "$REMOTE:BenchLanguages/six/"; }
field() { sed -n "s/.*$2=\([^ ]*\).*/\1/p" "$1" | tail -1; }
run() { # lang threads rep
  local f="$OUT/$1-t$2-r$3" rc same t0 pid watch load
  rm -f "$f.txt" "$f.stopped"; sleep 1; load=$(load1); t0=$(now)
  /usr/bin/time -l "$ROOT/prog/$1/run" "$ROOT/data" "$f.txt" "$2" $STEP >"$f.stdout" 2>"$f.time" & pid=$!
  ( s=0; while [ $s -lt $LIMIT ]; do sleep 5; s=$((s+5)); kill -0 $pid 2>/dev/null || exit 0; done; touch "$f.stopped"; pkill -KILL -P $pid ) >/dev/null 2>&1 & watch=$!
  wait $pid; rc=$?; WALL=$(minus "$(now)" "$t0"); kill $watch 2>/dev/null; wait $watch 2>/dev/null
  if [ -f "$f.stopped" ]; then same=STOPPED; elif [ $rc -ne 0 ]; then same="EXIT$rc"
  elif cmp -s "$f.txt" "$ROOT/expected/step$STEP.txt"; then same=yes; else same=NO; fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' $1 $2 $3 "$WALL" "$(field "$f.stdout" load_s)" "$(field "$f.stdout" compute_s)" \
    "$(field "$f.stdout" write_s)" "$(awk '/ real .* user .* sys/{print $3+$5}' "$f.time")" "$(awk '/maximum resident set size/{print $1}' "$f.time")" "$same" "$load" >>"$OUT/runs.tsv"
  say "$1-t$2-r$3 wall=$WALL compute=$(field "$f.stdout" compute_s) identical=$same load=$load"
}
run_all() {
  local rep lang; ROOT="$HOME/BenchLanguages/six"; OUT="$ROOT/out"; LOG=run.log; : >"$OUT/$LOG"; rm -f "$OUT/finished"
  pmset -g batt | grep -q "AC Power" || { echo "On battery power: plug in." >&2; exit 3; }
  ( cd "$ROOT/data" && shasum -a 256 -c SHA256SUMS ) >"$OUT/checksums.log" || { echo "data checksum mismatch" >&2; exit 1; }
  printf 'language\tthreads\trep\twall_s\tload_s\tcompute_s\twrite_s\tcpu_s\tpeak_bytes\tidentical\tload1_before\n' >"$OUT/runs.tsv"
  { sysctl hw.model machdep.cpu.brand_string hw.memsize hw.ncpu; sw_vers; state "before runs"; } >"$OUT/run-machine.txt" 2>&1
  for lang in $LANGS; do "$ROOT/prog/$lang/run" "$ROOT/data" "$OUT/warmup.txt" 1 2304 >"$OUT/warmup-$lang.log" 2>&1 && say "warm-up $lang ok" || say "warm-up $lang FAILED"; done
  for rep in 1 2 3; do for lang in $LANGS; do run $lang 1 $rep; run $lang $THREADS $rep; done; done
  state "after runs" >>"$OUT/run-machine.txt" 2>&1; touch "$OUT/finished"; say finished
}
start() { ssh "$REMOTE" "cd ~/BenchLanguages/six && LANGS='$LANGS' nohup ./bench-six.sh run >out/run.out 2>&1 </dev/null &"; }
pull() { rsync -a "$REMOTE:BenchLanguages/six/out/" "$OUT/m1/"; }
summary() { # median of compute and wall per language and thread count, max peak MB, median build
  awk -F'\t' 'function med(s, a,n,i,j,x){n=split(s,a," ");for(i=2;i<=n;i++){x=a[i]+0;for(j=i-1;j>0&&a[j]+0>x;j--)a[j+1]=a[j];a[j+1]=x};return n%2?a[(n+1)/2]:(a[n/2]+a[n/2+1])/2}
    FNR==1{next} FILENAME==ARGV[1]{b[$1]=b[$1]" "$3;next}
    {k=$1" "$2;c[k]=c[k]" "$6;w[k]=w[k]" "$4;if($9>p[k])p[k]=$9;if($10!="yes")bad[k]=bad[k]" "$10;if(!(k in seen)){seen[k]=1;o[++m]=k}}
    END{for(i=1;i<=m;i++){k=o[i];split(k,q," ");printf "%s threads=%s compute=%s (%s) wall=%s peakMB=%.1f build=%s %s\n",q[1],q[2],med(c[k]),c[k],med(w[k]),p[k]/1048576,med(b[q[1]]),(k in bad)?"BAD"bad[k]:"identical"}}' "$OUT/builds.tsv" "$OUT/m1/runs.tsv"; }
case "${1:-}" in build) build_all ;; push) push ;; start) start ;; run) run_all ;; pull) pull ;; summary) summary ;;
  *) echo "usage: tools/bench-six.sh build|push|start|pull|summary" >&2; exit 2 ;; esac
