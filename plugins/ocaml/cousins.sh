#!/bin/bash
# neighbouring capabilities, each really run; prints capability <TAB> works|fails <TAB> evidence
. ../env.sh; T="$OUT/cousins"; W="$(ocamlopt -where)"; mkdir -p "$T"
say() { printf '%s\t%s\t%s\n' "$1" "$2" "$(printf %s "$3" | tr '\n\t' '  ' | cut -c1-400)"; }
try() { # capability, what it shows, command: works when the command prints "ok ..."
  local got; got="$(cd "$T/$1" && eval "$3" 2>&1)"; case "$got" in *"ok "*) say "$1" works "$2: ${got##*$'\n'}" ;; *) say "$1" fails "$2: ${got:-no output}" ;; esac; }
for d in c_export library hot_code eval sandbox alt_sandbox_bytecode alt_contract_check; do
  mkdir -p "$T/$d"; cp cousins/* contract.ml contract.mli plugins/alpha_v[12].ml "$T/$d"; done
export W

try c_export "plugin and OCaml runtime in one object file (-output-complete-obj), linked by cc" \
  'ocamlopt -output-complete-obj contract.mli contract.ml alpha_v1.ml export.ml -o p.o && cc -I"$W" caller.c p.o -o a && ./a'
try library "shared library holding the plugin and the OCaml runtime, linked at build time" \
  'ocamlopt -output-complete-obj contract.mli contract.ml alpha_v1.ml export.ml -o libp.so && cc -I"$W" caller.c libp.so -o a && ./a'
try eval "bytecode program linked with the toplevel library; a native program has no equivalent in this installation" \
  'ocamlc -linkall -I +compiler-libs ocamlcommon.cma ocamlbytecomp.cma ocamltoplevel.cma contract.mli contract.ml eval.ml -o a && ./a <alpha_v1.ml'
try hot_code "a loaded module Alpha, called by another one, is loaded again in its second version" '
  mkdir -p 1 2; ocamlopt -opaque -c contract.mli contract.ml
  for v in 1 2; do sed /register/d alpha_v$v.ml >$v/alpha.ml; echo "val evaluate : float array -> float" >$v/alpha.mli
    ocamlopt -opaque -c $v/alpha.mli; ocamlopt -shared -I $v $v/alpha.ml -o alpha$v.cmxs; done
  ocamlopt -opaque -shared -I 1 user.ml -o user.cmxs
  ocamlopt -linkall -I +dynlink dynlink.cmxa contract.cmx hot.ml -o a && ./a alpha1.cmxs user.cmxs alpha2.cmxs'
# holds when alpha is served and both ways to read the file are refused
judge='got="$(./a alpha_v1.$x reads.$x external.$x)"; case "$got" in "alpha_v1=105 reads refused"*"external refused"*) echo "ok $got" ;; *) echo "$got" ;; esac'
try sandbox "native, Dynlink.allow_only [Contract; Stdlib__Array]; reads uses In_channel, external declares the runtime C function itself (1 = file opened)" '
  x=cmxs; ocamlopt -opaque -c contract.mli contract.ml; for p in alpha_v1 reads external; do ocamlopt -shared $p.ml -o $p.cmxs; done
  ocamlopt -linkall -I +dynlink dynlink.cmxa contract.cmx sandbox.ml -o a; '"$judge"
try alt_sandbox_bytecode "the same three plugins and host in bytecode" '
  x=cmo; ocamlc -c contract.mli contract.ml alpha_v1.ml reads.ml external.ml
  ocamlc -linkall -I +dynlink dynlink.cma contract.cmo sandbox.ml -o a; '"$judge"
try alt_contract_check "a plugin compiled against a changed contract (int array) is given to the real host" '
  mkdir -p new watched; sed "s/float array/int array/" contract.mli >new/contract.mli; ocamlopt -opaque -c new/contract.mli
  echo "let () = Contract.register (fun closes -> float closes.(0))" >old.ml; ocamlopt -shared -I new old.ml -o watched/old.cmxs
  rm -f contract.cm*; "$OUT/host" watch watched >log 2>&1 & h=$!; sleep 1; kill $h; wait $h 2>/dev/null
  grep -q "^loadfail old" log && grep -q "^ready" log && echo "ok refused: $(grep "^loadfail" log)" || cat log'
