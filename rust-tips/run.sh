#!/bin/bash
# Reruns every experiment, one timing at a time. Output: stdout and work/results.txt.
set -euo pipefail
cd "$(dirname "$0")"
unset CARGO_INCREMENTAL CARGO_TARGET_DIR RUSTFLAGS CARGO_BUILD_JOBS
RUNS=${RUNS:-5}
W=$PWD/work
rm -rf "$W" && mkdir -p "$W"
exec > >(tee "$W/results.txt") 2>&1

now() { perl -MTime::HiRes=time -e 'printf "%.6f", time'; }
secs() { local a; a=$(now); "$@" >"$W/cmd.log" 2>&1 || { cat "$W/cmd.log" >&2; return 1; }; echo "$(now) - $a" | bc; }
median() { sort -n | awk '{v[NR]=$1} END {print v[int((NR+1)/2)]}'; }
load() { echo "load: $(sysctl -n vm.loadavg)"; }

rustc -V; cargo -V; sysctl -n machdep.cpu.brand_string hw.ncpu; load
cargo build -q --release --bins
BIN=$PWD/target/release

# 1. builds: $1 name, $2 crate dir, $3 function that makes the one-line change, $4 shipping profile
builds() {
  local p i
  for p in $4 local; do
    for i in $(seq "$RUNS"); do (cd "$2" && cargo clean -q && secs cargo build --profile $p) >>"$W/$1-$p.clean"; done
    # one untimed change first, so every timed rebuild starts from a warm state
    for i in $(seq 0 "$RUNS"); do
      $3 "$i$RANDOM"
      (cd "$2" && secs cargo build --profile $p) >>"$W/$1-$p.rebuild"
    done
    sed -i '' 1d "$W/$1-$p.rebuild"
    echo "$1 $p: clean $(median <"$W/$1-$p.clean") s, one-line rebuild $(median <"$W/$1-$p.rebuild") s"
    load
  done
}
# a one-line edit inside a function body that changes the generated code
edit_big() {
  perl -pi -e "s/let mut x = seed(\.wrapping_add\(\d+\))?;/let mut x = seed.wrapping_add($1);/" "$W/big/src/m7.rs"
  grep -q "wrapping_add($1);" "$W/big/src/m7.rs"
}
# the existing crate: one statement inside runner::run that leaves the results alone
edit_lb() {
  perl -pi -e "s/(let jobs = units\(.*?\(&mut results\);).*/\$1 std::hint::black_box($1_u64);/" "$W/langbench/src/runner.rs"
  grep -q "black_box($1_u64)" "$W/langbench/src/runner.rs"
}

"$BIN/gen" "$W/big"
echo "generated crate: 1 crate, $(cat "$W"/big/src/*.rs | wc -l | tr -d ' ') lines, $(ls "$W"/big/src | wc -l | tr -d ' ') files"
builds big "$W/big" edit_big release
# runtime of the same source under both profiles
edit_big 1
for p in release local; do (cd "$W/big" && cargo clean -q && cargo build -q --profile $p && cp target/$p/big "$W/big-$p.bin"); done
for i in $(seq "$RUNS"); do
  for p in release local; do secs "$W/big-$p.bin" 300 >>"$W/big-$p.run"; cp "$W/cmd.log" "$W/big-$p.out"; done
done
cmp "$W/big-release.out" "$W/big-local.out"
for p in release local; do echo "big $p: run $(median <"$W/big-$p.run") s"; done

# the existing rust/ crate, on a copy. Its build.rs refuses opt-level 3, so its shipping profile is "light".
cp -R ../rust "$W/langbench" && rm -rf "$W/langbench/target"
printf '\n[profile.local]\ninherits = "light"\nincremental = true\n\n[workspace]\n' >>"$W/langbench/Cargo.toml"
builds langbench "$W/langbench" edit_lb light
for p in light local; do (cd "$W/langbench" && cargo build -q --profile $p); done
for i in $(seq "$RUNS"); do
  for p in light local; do
    secs "$W/langbench/target/$p/langbench" ../data "$W/lb-$p.txt" 1 16 >>"$W/lb-$p.run"
    cmp "$W/lb-$p.txt" ../expected/step16.txt
  done
done
for p in light local; do echo "langbench $p: run $(median <"$W/lb-$p.run") s"; done

# 2. sha2
CARGO_TARGET_DIR=target/soft cargo build -q --release --bin sha
CARGO_TARGET_DIR=target/asm cargo build -q --release --bin sha --features asm
grep -A1 'name = "sha2' Cargo.lock | paste -sd' ' -
"$BIN/sha" gen "$W/folder"
du -sh "$W/folder"
cat "$W"/folder/* >/dev/null # warm the file cache
for algo in sha256 sha512; do
  for i in $(seq "$RUNS"); do
    for v in soft asm; do target/$v/release/sha $algo "$W/folder" >"$W/$algo-$v.digests" 2>>"$W/$algo-$v.time"; done
    cmp "$W/$algo-soft.digests" "$W/$algo-asm.digests"
  done
  [ "$(wc -l <"$W/$algo-asm.digests")" -eq 2000 ]
  for v in soft asm; do echo "$algo $v: $(median <"$W/$algo-$v.time") s"; done
done
load

# 3. and 4.
"$BIN/paths" "$W"
load
"$BIN/gitq" "$W/repo"
load
