#!/bin/bash
# neighbouring capabilities, each really run; prints capability <TAB> works|fails <TAB> evidence
. ../env.sh; T="$OUT/cousins"; mkdir -p "$T"; cp plugins/alpha_v1.kujo plugins/alpha_v2.kujo "$T"
say() { printf '%s\t%s\t%s\n' "$1" "$2" "$(printf %s "$3" | tr '\n\t' '  ' | cut -c1-400)"; }
try() { # capability, what it shows, command: works when the command prints "ok ..."
  local got; got="$(cd "$T" && eval "$3" 2>&1)"; case "$got" in *"ok "*) say "$1" works "$2: ${got##*$'\n'}" ;; *) say "$1" fails "$2: ${got:-no output}" ;; esac; }

# a loop calls m.evaluate while m.kujo changes under it: does it ever see the new code without importing again?
cp "$T/alpha_v1.kujo" "$T/live.kujo"
cat >"$T/hot.kujo" <<'K'
import live
closes := [100.0, 102.0, 101.0, 105.0, 107.0, 106.0, 110.0, 109.0]
before := live.evaluate(closes)
write_file("live.kujo", read_file("alpha_v2.kujo"), true)
sleep(200)
after := live.evaluate(closes)
if after == 9.0 { print("ok running code replaced") } else { print("file changed on disk, the loaded function still returns " + to_string(after)) }
K
try hot_code "file of an imported module changed under a running program" 'kujo run hot.kujo'

cat >"$T/eval.kujo" <<'K'
print("ok eval gave " + to_string(eval("40 + 2")))
K
try eval "eval of a string: no such function (eval_file is the way round)" 'kujo run eval.kujo'

cat >"$T/eval_file.kujo" <<'K'
write_file("typed.kujo", "export func answer() { return 40 + 2 }", true)
from typed import answer
print("ok the text gave " + to_string(answer()))
K
try eval_file "source text written to a file by the program, then imported in the same process" 'kujo run eval_file.kujo'

cat >"$T/peek.kujo" <<'K'
export func evaluate(closes) { return len(read_file("secret.txt")) }
K
echo secret >"$T/secret.txt"
cat >"$T/box.kujo" <<'K'
import alpha_v1
import peek
closes := [100.0, 110.0]
mut seen := "nothing"
try { seen = "the file, length " + to_string(peek.evaluate(closes)) } except err { seen = to_string(err.message) }
if contains(seen, "length") { print("the plugin read " + seen) } else { print("ok the plugin got '" + seen + "' and the host went on: " + to_string(alpha_v1.evaluate(closes))) }
K
try sandbox "whole process under kujo run --untrusted, a plugin reads a file" 'kujo run --untrusted box.kujo'
try c_export "object file for a C program: the CLI has no build command" 'kujo build alpha_v1.kujo -o alpha.o'
try library "library: the CLI has no build command" 'kujo build --lib alpha_v1.kujo'
try wasm "WebAssembly: the CLI has no build command" 'kujo build --target wasm32 alpha_v1.kujo'
