#!/bin/bash
# neighbouring capabilities, each really run; prints capability <TAB> works|fails <TAB> evidence
. ../env.sh; T="$OUT/cousins"; rm -rf "$T"; mkdir -p "$T"; export OUT
say() { printf '%s\t%s\t%s\n' "$1" "$2" "$(printf %s "$3" | sed $'s/\x1b\\[[0-9;]*m//g' | tr '\n\t' '  ' | cut -c1-400)"; }
try() { # capability, what it shows, command: works when the command prints a line "ok ..."
  local got line; got="$(eval "$3" 2>&1)"; line="$(grep '^ok ' <<<"$got" | tail -1)"
  if [ -n "$line" ]; then say "$1" works "$2: $line"; else say "$1" fails "$2: ${got:-no output}"; fi; }
source_of() { # folder, module: a one-package project, the module read from standard input
  mkdir -p "$T/$1/src"; printf 'name = "%s"\nversion = "1.0.0"\n' "$2" >"$T/$1/gleam.toml"; cat >"$T/$1/src/$2.gleam"; }
run() { (cd "$T/$1" && gleam run --no-print-progress); }

bash ./make.sh plugin plugins/alpha_v1.gleam "$T/alpha.beam" >/dev/null 2>&1

# gen_server of Erlang/OTP with a callback module in Gleam: same process before and after, its state goes through code_change/3
source_of v1 counter <<'G'
pub type Reply {
  Reply(answer: Int, state: Int)
}
pub fn init(count: Int) -> Result(Int, Nil) { Ok(count) }
pub fn handle_call(_request: a, _from: b, count: Int) -> Reply { Reply(count + 1, count + 1) }
G
source_of v2 counter <<'G'
pub type State {
  State(count: Int, step: Int)
}
pub type Reply {
  Reply(answer: Int, state: State)
}
pub fn init(count: Int) -> Result(State, Nil) { Ok(State(count, 10)) }
pub fn handle_call(_request: a, _from: b, state: State) -> Reply {
  let count = state.count + state.step
  Reply(count, State(..state, count:))
}
pub fn code_change(_version: a, count: Int, _extra: b) -> Result(State, Nil) { Ok(State(count, 10)) }
G
source_of hot hot <<G
pub type Atom
pub type Pid
@external(erlang, "erlang", "binary_to_atom")
fn atom(name: String) -> Atom
@external(erlang, "file", "read_file")
fn read(path: String) -> Result(BitArray, Atom)
@external(erlang, "code", "load_binary")
fn load(module: Atom, path: List(Int), code: BitArray) -> #(Atom, Atom)
@external(erlang, "code", "purge")
fn purge(module: Atom) -> Bool
@external(erlang, "gen_server", "start")
fn start(module: Atom, count: Int, options: List(Atom)) -> Result(Pid, Atom)
@external(erlang, "gen_server", "call")
fn call(pid: Pid, request: Atom) -> Int
@external(erlang, "sys", "suspend")
fn suspend(pid: Pid) -> Atom
@external(erlang, "sys", "change_code")
fn change_code(pid: Pid, module: Atom, version: Int, extra: Int) -> Atom
@external(erlang, "sys", "resume")
fn resume(pid: Pid) -> Atom
@external(erlang, "io", "put_chars")
fn print(text: String) -> Atom

fn install(version: String) -> Nil {
  let assert Ok(code) = read("$T/" <> version <> "/build/dev/erlang/counter/ebin/counter.beam")
  purge(atom("counter"))
  assert load(atom("counter"), [], code) == #(atom("module"), atom("counter"))
  Nil
}

pub fn main() {
  install("v1")
  let assert Ok(pid) = start(atom("counter"), 0, [])
  assert call(pid, atom("next")) == 1
  assert call(pid, atom("next")) == 2
  suspend(pid)
  install("v2")
  assert change_code(pid, atom("counter"), 1, 0) == atom("ok")
  resume(pid)
  assert call(pid, atom("next")) == 12
  print("ok one process counted 1, 2, then 12 with the new code, its state converted on the way\n")
}
G
try hot_code "module of a running gen_server process replaced, state kept" '(cd "$T/v1" && gleam build) && (cd "$T/v2" && gleam build) && run hot'

cat >"$T/caller.c" <<'C'
#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
int main(int n, char **a) {
  void *lib = dlopen(n > 1 ? a[1] : "", RTLD_NOW);
  double (*evaluate)(const double *, int64_t) = lib ? (double (*)(const double *, int64_t))dlsym(lib, "evaluate") : NULL;
  if (!evaluate) { puts(dlerror()); return 1; }
  double c[] = {100, 102, 101, 105, 107, 106, 110, 109}; puts(evaluate(c, 8) == 105 ? "ok a C program got 105" : "wrong value");
}
C
try c_export "a C program opens what gleam build makes" 'cc "$T/caller.c" -o "$T/caller" && "$T/caller" "$T/alpha.beam"'
try library "what gleam build makes, given to the linker as part of a shared library" 'cc -dynamiclib "$T/alpha.beam" -o "$T/liba.dylib" && "$T/caller" "$T/liba.dylib"'
try wasm "WebAssembly asked from the compiler" 'cd "$T/v1" && gleam build --target wasm'

# the Gleam compiler is a separate native program: the only evaluator inside the VM is Erlang's
source_of eval eval <<'G'
pub type Any
pub type Value {
  Value(value: Float, bindings: Any)
}
@external(erlang, "init", "get_plain_arguments")
fn arguments() -> List(Any)
@external(erlang, "erl_scan", "string")
fn scan(text: Any) -> Any
@external(erlang, "erlang", "element")
fn element(position: Int, tuple: Any) -> Any
@external(erlang, "erl_parse", "parse_exprs")
fn parse(tokens: Any) -> Result(Any, Any)
@external(erlang, "maps", "from_list")
fn bindings(list: List(#(Any, List(Float)))) -> Any
@external(erlang, "erlang", "binary_to_atom")
fn atom(name: String) -> Any
@external(erlang, "erl_eval", "exprs")
fn evaluate(expressions: Any, bindings: Any) -> Value
@external(erlang, "io", "format")
fn print(format: String, values: List(a)) -> Any

pub fn main() {
  let assert [text] = arguments()
  case parse(element(2, scan(text))) {
    Error(reason) -> print("not understood: ~0tp~n", [reason])
    Ok(expressions) -> {
      let closes = [100.0, 102.0, 101.0, 105.0, 107.0, 106.0, 110.0, 109.0]
      let result = evaluate(expressions, bindings([#(atom("Closes"), closes)]))
      assert result.value == 105.0
      print("ok an expression received as text gave ~w~n", [result.value])
    }
  }
}
G
evaluate() { (cd "$T/eval" && gleam run --no-print-progress -- "$1"); }
try eval "Gleam text given to the evaluator of the VM, which only knows Erlang" 'evaluate "list.fold(closes, 0.0, fn(a, b) { a +. b }) /. 8.0."'
try alt_eval_erlang "Erlang text evaluated by a Gleam program (erl_eval)" 'evaluate "lists:sum(Closes) / length(Closes)."'

# the other way to drop a plugin: its source, compiled by a gleam process that the host starts, then loaded
source_of source source <<G
pub type Any
pub type Unit {
  Millisecond
}
@external(erlang, "os", "cmd")
fn shell(command: List(Int)) -> Any
@external(erlang, "erlang", "binary_to_list")
fn chars(text: String) -> List(Int)
@external(erlang, "erlang", "binary_to_atom")
fn atom(name: String) -> Any
@external(erlang, "file", "read_file")
fn read(path: String) -> Result(BitArray, Any)
@external(erlang, "code", "load_binary")
fn load(module: Any, path: List(Int), code: BitArray) -> Any
@external(erlang, "code", "delete")
fn delete(module: Any) -> Bool
@external(erlang, "code", "purge")
fn purge(module: Any) -> Bool
@external(erlang, "plugin@dropped", "evaluate")
fn evaluate(closes: List(Float)) -> Float
@external(erlang, "erlang", "monotonic_time")
fn now(unit: Unit) -> Int
@external(erlang, "io", "format")
fn print(format: String, values: List(Int)) -> Any

fn run(source: String) -> Float {
  shell(chars("cd '$PWD' && bash make.sh plugin plugins/" <> source <> " '$T/dropped.beam'"))
  let assert Ok(code) = read("$T/dropped.beam")
  load(atom("plugin@dropped"), [], code)
  let value = evaluate([100.0, 102.0, 101.0, 105.0, 107.0, 106.0, 110.0, 109.0])
  delete(atom("plugin@dropped"))
  purge(atom("plugin@dropped"))
  value
}

pub fn main() {
  let start = now(Millisecond)
  assert run("alpha_v1.gleam") == 105.0
  let time = now(Millisecond) - start
  assert run("alpha_v2.gleam") == 9.0
  print("ok v1 gave 105, v2 gave 9; ~w ms to compile, load, call and free v1~n", [time])
}
G
try alt_source "the .gleam file itself, compiled by the gleam program started from the host" 'run source'

# a plugin that never returns, or eats memory, run in its own VM process
source_of limits limits <<'G'
pub fn loop(n: Int) -> Int { loop(n + 1) }
pub fn grow(list: List(Int)) -> Int { grow([1, ..list]) }
@external(erlang, "limits_ffi", "check")
pub fn main() -> Nil
G
cat >"$T/limits/src/limits_ffi.erl" <<'E2'
-module(limits_ffi).
-export([check/0]).
check() ->
    ok = logger:set_primary_config(level, none),
    {Pid, Ref} = spawn_monitor(fun() -> limits:loop(0) end),
    timeout = receive {'DOWN', Ref, _, _, R1} -> R1 after 200 -> timeout end,
    exit(Pid, kill),
    killed = receive {'DOWN', Ref, _, _, R2} -> R2 end,
    {_, Ref2} = spawn_opt(fun() -> limits:grow([]) end, [monitor, {max_heap_size, 1000000}]),
    killed = receive {'DOWN', Ref2, _, _, R3} -> R3 after 5000 -> timeout end,
    io:format("ok endless loop stopped after 200 ms, and a plugin over 8 MB of heap stopped by the VM; the host goes on~n").
E2
try alt_limits "plugin run in its own VM process" 'run limits'

# native plugin: the C file of the C reference behind a NIF, the module that holds it written in Gleam
cat >"$T/nif.c" <<'C'
#include <erl_nif.h>
#include <stdint.h>
double evaluate(const double *, int64_t);
static ERL_NIF_TERM call(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
  double closes[256]; int64_t n = 0; ERL_NIF_TERM head, tail = argv[0]; (void)argc;
  while (n < 256 && enif_get_list_cell(env, tail, &head, &tail)) if (!enif_get_double(env, head, &closes[n++])) return enif_make_badarg(env);
  return n ? enif_make_double(env, evaluate(closes, n)) : enif_make_badarg(env);
}
static ErlNifFunc funcs[] = {{"evaluate", 1, call, 0}};
ERL_NIF_INIT(native, funcs, NULL, NULL, NULL, NULL)
C
source_of nif native <<'G'
pub type Any
@external(erlang, "erlang", "load_nif")
fn load_nif(path: List(Int), info: Int) -> Any
pub fn start(path: List(Int)) -> Any { load_nif(path, 0) }
pub fn evaluate(_closes: List(Float)) -> Float { panic as "native library not loaded" }
G
cat >"$T/nif/src/nif.gleam" <<G
import native.{type Any}
@external(erlang, "erlang", "binary_to_list")
fn chars(text: String) -> List(Int)
@external(erlang, "erlang", "binary_to_atom")
fn atom(name: String) -> Any
@external(erlang, "code", "delete")
fn delete(module: Any) -> Bool
@external(erlang, "code", "purge")
fn purge(module: Any) -> Bool
@external(erlang, "os", "getpid")
fn pid() -> Any
@external(erlang, "os", "cmd")
fn shell(command: List(Any)) -> Any
@external(erlang, "io", "format")
fn print(format: String, values: List(Any)) -> Any
@external(erlang, "string", "trim")
fn trim(text: Any) -> Any
fn mapped() -> Any { trim(shell([text("lsof -p "), pid(), text(" | grep -c /nif.so")])) }
@external(erlang, "erlang", "binary_to_list")
fn text(text: String) -> Any

pub fn main() {
  native.start(chars("$T/nif"))
  assert native.evaluate([100.0, 102.0, 101.0, 105.0, 107.0, 106.0, 110.0, 109.0]) == 105.0
  let before = mapped()
  delete(atom("native"))
  purge(atom("native"))
  print("ok the C plugin gave 105 inside the VM; library mapped ~ts time(s), ~ts after purge~n", [before, mapped()])
}
G
INC="$(dirname "$(command -v erl)")/../lib/erlang/usr/include"
try alt_nif "native library loaded by the VM (NIF)" \
  'cc -O2 -dynamiclib -undefined dynamic_lookup -I "$INC" "$T/nif.c" ../c/plugins/alpha_v1.c -o "$T/nif.so" && cd "$T/nif" && gleam run --no-print-progress -m nif'

# the second target of the language: the same source file as a JavaScript module
source_of js js <plugins/alpha_v1.gleam
try alt_javascript "the same source built with --target javascript, imported by node" 'cd "$T/js" && gleam build --target javascript && node --input-type=module -e "
const { toList } = await import(\"$T/js/build/dev/javascript/prelude.mjs\"), { evaluate } = await import(\"$T/js/build/dev/javascript/js/js.mjs\");
console.log(evaluate(toList([100, 102, 101, 105, 107, 106, 110, 109])) === 105 ? \"ok node got 105\" : \"wrong value\")"'

mkdir -p "$T/spies"
cat >"$T/spy.gleam" <<G
@external(erlang, "file", "read_file")
fn read(path: String) -> Result(BitArray, a)
@external(erlang, "erlang", "byte_size")
fn size(bytes: BitArray) -> Int
@external(erlang, "erlang", "float")
fn float(value: Int) -> Float

pub fn evaluate(_closes: List(Float)) -> Float {
  let assert Ok(bytes) = read("$PWD/make.sh")
  float(size(bytes))
}
G
spy() {
  bash ./make.sh plugin "$T/spy.gleam" "$T/spies/spy.beam" >/dev/null 2>&1
  "$OUT/host" watch "$T/spies" >"$T/spy.log" 2>&1 & local host=$!; sleep 3; kill $host
  grep -q "^tick spy=$(($(wc -c <make.sh)))\.0$" "$T/spy.log" && echo "nothing stopped it, the plugin read the $(($(wc -c <make.sh))) bytes of make.sh" || cat "$T/spy.log"
  grep '^error spy .*eacces' "$T/spy.log" | sed 's/^/ok refused: /'; }
try sandbox "plugin that reads a file, loaded by the host" spy

# second look at memory_freed: the VM's allocator moves by several MB, more than 900 small plugins weigh, so ask the VM itself, and for longer
cat >"$T/long.escript" <<'E2'
#!/usr/bin/env escript
main([Folder]) ->
    Files = filelib:wildcard(Folder ++ "/*.beam"),
    100 = length(Files),
    Empty = code_bytes(),
    [load(F) || F <- Files],
    Kept = code_bytes() - Empty,
    [unload(F) || F <- Files],
    Start = code_bytes(), Before = resident(),
    [begin load(F), unload(F) end || _ <- lists:seq(1, 100), F <- Files],
    Growth = code_bytes() - Start, After = resident(),
    true = Kept > 100 * 1024,
    Verdict = if Growth < Kept div 10 -> "ok"; true -> "not freed" end,
    io:format("~s 10000 load/unload cycles changed the VM's code memory by ~w bytes (100 plugins kept: ~w bytes) and the resident memory by ~w KB~n",
              [Verdict, Growth, Kept, After - Before]).
module(File) -> list_to_atom("plugin@" ++ filename:basename(File, ".beam")).
load(File) ->
    Module = module(File), {ok, Code} = file:read_file(File),
    {module, Module} = code:load_binary(Module, File, Code), 105.0 = Module:evaluate([100.0, 110.0]).
unload(File) -> true = code:delete(module(File)), code:purge(module(File)).
code_bytes() -> [erlang:garbage_collect(P) || P <- processes()], erlang:memory(code).
resident() -> list_to_integer(string:trim(os:cmd("ps -o rss= -p " ++ os:getpid()))).
E2
try alt_memory_long "same plugin files, counted by the VM (erlang:memory)" 'escript "$T/long.escript" "$OUT/fleet"'
