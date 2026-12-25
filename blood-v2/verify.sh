#!/bin/sh
# Checks, lints, tests and builds the package, then compares every step-16 results file with the
# expected one. Add `full` to run step 1 at 10 threads in the light build too.
set -eu
cd "$(dirname "$0")"
blood="${BLOOD:-$HOME/.blood/bin/blood}"

"$blood" check
"$blood" lint
"$blood" test
mkdir -p bin
"$blood" build langbench.main --dev -o bin/langbench-none
"$blood" build langbench.light.main --opt 1 -o bin/langbench-light

run() { # build threads step
    out="../out/blood-v2-$1-t$2-step$3.txt"
    "bin/langbench-$1" ../data "$out" "$2" "$3"
    cmp "$out" "../expected/step$3.txt"
    echo "identical: $out"
}
for build in none light; do
    run "$build" 10 16
    run "$build" 1 16
done
if [ "${1:-}" = full ]; then run light 10 1; fi
