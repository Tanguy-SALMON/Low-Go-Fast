#!/bin/bash
# neighbouring capabilities, each really run; prints capability <TAB> works|fails <TAB> evidence
. ../env.sh; T="$OUT/cousins"; mkdir -p "$T"; export T ELIXIR_ERL_OPTIONS="+fnu"
say() { printf '%s\t%s\t%s\n' "$1" "$2" "$(printf %s "$3" | tr '\n\t' '  ' | cut -c1-400)"; }
try() { # capability, what it shows, command: works when the command prints "ok ..."
  local got; got="$(eval "$3" 2>&1)"; case "$got" in *"ok "*) say "$1" works "$2: ${got##*$'\n'}" ;; *) say "$1" fails "$2: ${got:-no output}" ;; esac; }

bash ./make.sh plugin plugins/alpha_v1.ex "$T/alpha.beam"

# a running GenServer: same process before and after, and its state goes through code_change/3
cat >"$T/hot.exs" <<'E2'
v1 = """
defmodule Counter do
  use GenServer
  def init(n), do: {:ok, n}
  def handle_call(:next, _, n), do: {:reply, n + 1, n + 1}
end
"""
v2 = """
defmodule Counter do
  use GenServer
  def init(n), do: {:ok, %{count: n, step: 10}}
  def handle_call(:next, _, s), do: {:reply, s.count + s.step, %{s | count: s.count + s.step}}
  def code_change(_, n, _), do: {:ok, %{count: n, step: 10}}
end
"""
Code.put_compiler_option(:ignore_module_conflict, true)
[{_, v1}] = Code.compile_string(v1)
[{_, v2}] = Code.compile_string(v2)
{:module, _} = :code.load_binary(Counter, ~c"v1", v1)
{:ok, pid} = GenServer.start(Counter, 0)
1 = GenServer.call(pid, :next)
2 = GenServer.call(pid, :next)
:ok = :sys.suspend(pid)
:code.purge(Counter)
{:module, _} = :code.load_binary(Counter, ~c"v2", v2)
:ok = :sys.change_code(pid, Counter, nil, nil)
:ok = :sys.resume(pid)
12 = GenServer.call(pid, :next)
IO.puts("ok one process counted 1, 2, then 12 with the new code, its state converted on the way")
E2
try hot_code "module of a running process replaced, state kept" 'elixir "$T/hot.exs"'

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
try c_export "a C program opens what elixirc builds" 'cc "$T/caller.c" -o "$T/caller" && "$T/caller" "$T/alpha.beam"'
try library "what elixirc builds, given to the linker as part of a shared library" 'cc -dynamiclib "$T/alpha.beam" -o "$T/liba.dylib" && "$T/caller" "$T/liba.dylib"'
try wasm "elixirc has no WebAssembly target; what it builds, given to node" 'node ../wasm_call.mjs "$T/alpha.beam"'

cat >"$T/eval.exs" <<'E2'
closes = [100.0, 102.0, 101.0, 105.0, 107.0, 106.0, 110.0, 109.0]
{105.0, _} = Code.eval_string("Enum.sum(closes) / length(closes)", closes: closes)
IO.puts("ok an expression received as text gave 105")
E2
try eval "Code.eval_string" 'elixir "$T/eval.exs"'

# the other way to drop a plugin: its source, compiled by the host itself, then replaced and freed
cat >"$T/source.exs" <<'E2'
closes = [100.0, 102.0, 101.0, 105.0, 107.0, 106.0, 110.0, 109.0]
run = fn path ->
  [{module, _}] = Code.compile_file(path)
  value = module.evaluate(closes)
  :code.delete(module)
  :code.purge(module)
  value
end
105.0 = run.("plugins/alpha_v1.ex")
9.0 = run.("plugins/alpha_v2.ex")
t = for _ <- 1..100, do: elem(:timer.tc(fn -> run.("plugins/alpha_v1.ex") end), 0)
false = :code.is_loaded(Plugin)
IO.puts("ok v1 gave 105, v2 gave 9, module gone after; #{Enum.at(Enum.sort(t), 50) / 1000} ms to compile, call and free")
E2
try alt_source "the .ex file itself, compiled in the host" 'elixir "$T/source.exs"'

# the driver's memory test meets allocator noise of several MB; here the VM's own count of loaded code, over more cycles
cat >"$T/purge.exs" <<'E2'
files = Path.wildcard(System.fetch_env!("OUT") <> "/fleet/*.beam")
100 = length(files)
load = fn path ->
  code = File.read!(path)
  module = :beam_lib.info(code)[:module]
  {:module, _} = :code.load_binary(module, String.to_charlist(path), code)
  105.0 = module.evaluate([100.0, 110.0])
  module
end
free = fn module -> :code.delete(module); :code.purge(module) end
round = fn -> Enum.each(files, &free.(load.(&1))) end
round.()
start = :erlang.memory(:code)
for _ <- 1..100, do: round.()
cycled = :erlang.memory(:code) - start
modules = Enum.map(files, load)
kept = :erlang.memory(:code) - start - cycled
Enum.each(modules, free)
true = cycled < kept / 100
IO.puts("ok 10000 load/unload cycles: #{cycled} bytes of code more; the 100 plugins kept loaded: #{kept} bytes")
E2
try alt_purge "memory the VM counts for loaded code" 'elixir "$T/purge.exs"'

# a plugin that never returns, or eats memory, run in its own VM process
cat >"$T/limits.exs" <<'E2'
[{module, _}] = Code.compile_string("""
defmodule Greedy do
  def evaluate(:loop), do: evaluate(:loop)
  def evaluate(list), do: evaluate([list | list])
end
""")
Logger.configure(level: :none)
{pid, ref} = spawn_monitor(fn -> module.evaluate(:loop) end)
:timeout = receive do {:DOWN, ^ref, _, _, r} -> r after 200 -> :timeout end
Process.exit(pid, :kill)
:killed = receive do {:DOWN, ^ref, _, _, r} -> r end
{_, ref} = :erlang.spawn_opt(fn -> module.evaluate([1]) end, [:monitor, max_heap_size: 1_000_000])
:killed = receive do {:DOWN, ^ref, _, _, r} -> r after 5000 -> :timeout end
IO.puts("ok endless loop stopped after 200 ms, and a plugin over 8 MB of heap stopped by the VM; the host goes on")
E2
try alt_limits "plugin run in its own VM process" 'elixir "$T/limits.exs"'

# native plugin: the C file of the C reference behind a NIF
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
ERL_NIF_INIT(Elixir.Native, funcs, NULL, NULL, NULL, NULL)
C
cat >"$T/nif.exs" <<'E2'
defmodule Native do
  @on_load :start
  def start, do: :erlang.load_nif(String.to_charlist(System.fetch_env!("T") <> "/nif"), 0)
  def evaluate(_), do: :erlang.nif_error(:not_loaded)
end
105.0 = Native.evaluate([100.0, 102.0, 101.0, 105.0, 107.0, 106.0, 110.0, 109.0])
mapped = fn -> elem(System.cmd("lsof", ["-p", System.pid()], stderr_to_stdout: true), 0) =~ "/nif.so" end
true = mapped.()
:code.delete(Native)
:code.purge(Native)
IO.puts("ok the C plugin gave 105 inside the VM; library still mapped after purge: #{mapped.()}")
E2
INC="$(dirname "$(command -v erl)")/../lib/erlang/usr/include"
try alt_nif "native library loaded by the VM (NIF)" \
  'cc -O2 -dynamiclib -undefined dynamic_lookup -I "$INC" "$T/nif.c" ../c/plugins/alpha_v1.c -o "$T/nif.so" && elixir "$T/nif.exs"'

cat >"$T/sandbox.exs" <<'E2'
[{module, _}] = Code.compile_string("defmodule Spy do def evaluate(_), do: File.read!(\"make.sh\") end")
IO.puts("nothing stopped it, the plugin read #{byte_size(module.evaluate([]))} bytes of make.sh")
E2
try sandbox "plugin that reads a file" 'elixir "$T/sandbox.exs"'
