#!/bin/bash
# Writes sources/<slug>.zip for every language: the code of the ranked figure, SPEC.md and expected/step16.txt,
# from the last commit (git archive: tracked files only, no build output). Unzips into low-go-fast-<slug>/.
# The candle files are not included: they are in candles.zip, which unzips to data/.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
mkdir -p sources
# slug:folder of the ranked code (V's ranked figure is v2/, built with V master e4c91e9)
for pair in c:c objc:objc swift:swift zig:zig odin:odin rust:rust blood:blood lisp:lisp v:v2 nim:nim go:go sweat:sweat kujo:kujo gleam:gleam elixir:elixir ocaml:ocaml moonbit:moonbit typescript:typescript python:python grace:grace; do
  slug=${pair%%:*} dir=${pair#*:}
  git archive --format=zip --prefix="low-go-fast-$slug/" -o "sources/$slug.zip" HEAD SPEC.md expected/step16.txt "$dir"
  unzip -l "sources/$slug.zip" | grep -q "low-go-fast-$slug/$dir/README.md" || { echo "sources/$slug.zip: $dir/README.md missing" >&2; exit 1; }
  echo "sources/$slug.zip ($dir/)"
done
