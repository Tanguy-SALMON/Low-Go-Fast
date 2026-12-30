#!/bin/bash
# neighbouring capabilities, each really run; prints capability <TAB> works|fails <TAB> evidence
. ../env.sh; T="$OUT/cousins"; mkdir -p "$T"; cp plugins/*.py "$T"; export PYTHONDONTWRITEBYTECODE=1
say() { printf '%s\t%s\t%s\n' "$1" "$2" "$(printf %s "$3" | tr '\n\t' '  ' | cut -c1-400)"; }
try() { # capability, what it shows, command: works when the last line printed is "ok ..."
  local got; got="$(cd "$T" && eval "$3" 2>&1)"; case "${got##*$'\n'}" in "ok "*) say "$1" works "$2: ${got##*$'\n'}" ;; *) say "$1" fails "$2: ${got:-no output}" ;; esac; }

# a thread stays inside run() while the module is reloaded: does it use the new evaluate, and keep its count?
cat >"$T/live_v1.txt" <<'P'
import time
if 'calls' not in globals(): calls = 0
def evaluate(closes): return sum(closes) / len(closes)
def run(closes, seen):
    global calls
    while calls < 400:
        calls += 1
        seen.append(evaluate(closes))
        time.sleep(.001)
P
sed 's/return sum.*/return closes[-1] - closes[0]/' "$T/live_v1.txt" >"$T/live_v2.txt"
cat >"$T/hot.py" <<'P'
import importlib, shutil, threading, time
shutil.copyfile('live_v1.txt', 'live.py')
import live
closes, seen = [100.0, 102.0, 101.0, 105.0, 107.0, 106.0, 110.0, 109.0], []
held = live.evaluate
t = threading.Thread(target=live.run, args=(closes, seen)); t.start()
while len(seen) < 50: time.sleep(.001)
shutil.copyfile('live_v2.txt', 'live.py')
importlib.reload(live)
t.join()
assert seen[0] == 105 and seen[-1] == 9 and live.calls == len(seen) == 400 and seen == sorted(seen, reverse=True), (seen[0], seen[-1], live.calls)
assert held(closes) == 105
print(f'ok the running loop went from 105 to 9 after {seen.count(105.0)} calls and its count went on to {live.calls}; a reference taken before the reload still gives {held(closes):g}')
P
try hot_code "importlib.reload while a thread is inside the module" 'python3 hot.py'

# C calls evaluate through a small glue file that embeds the interpreter
cat >"$T/caller.c" <<'C'
#include <stdint.h>
#include <stdio.h>
double evaluate(const double *, int64_t);
int main(void) { double c[] = {100, 102, 101, 105, 107, 106, 110, 109}, v = evaluate(c, 8); puts(v == 105 ? "ok a C program got 105" : "wrong value"); }
C
cat >"$T/glue.c" <<'C'
#include <Python.h>
#include <math.h>
double evaluate(const double *closes, int64_t count) {
  static PyObject *fn;
  if (!fn) {
    Py_Initialize(); PyRun_SimpleString("import sys; sys.path.insert(0, '.')");
    PyObject *m = PyImport_ImportModule("alpha_v1");
    if (!m || !(fn = PyObject_GetAttrString(m, "evaluate"))) { PyErr_Print(); return NAN; }
  }
  PyObject *list = PyList_New(count);
  for (int64_t i = 0; i < count; i++) PyList_SetItem(list, i, PyFloat_FromDouble(closes[i]));
  PyObject *r = PyObject_CallOneArg(fn, list); Py_DECREF(list);
  if (!r) { PyErr_Print(); return NAN; }
  double v = PyFloat_AsDouble(r); Py_DECREF(r); return v;
}
C
try c_export "C program with the interpreter embedded (libpython3.15.a, 20 lines of glue), alpha_v1.py read at run time" \
  'cc -O2 $(python3-config --includes) caller.c glue.c $(python3-config --ldflags --embed) -o embed && ./embed'
try library "the only compiler Python ships, py_compile, makes bytecode that a C linker refuses" \
  'python3 -c "import py_compile; py_compile.compile(\"alpha_v1.py\", \"alpha.pyc\", doraise=True)" && cc caller.c alpha.pyc -o linked && ./linked'

cat >"$T/eval.py" <<'P'
space = {}
exec(open('alpha_v1.py').read(), space)
v = space['evaluate']([100.0, 102.0, 101.0, 105.0, 107.0, 106.0, 110.0, 109.0])
print('ok exec of a string defined evaluate, which gave 105' if v == 105 else f'wrong value {v}')
P
try eval "exec of source text" 'python3 eval.py'

# two restrictions the language offers; a sandbox holds only when neither plugin reads the file
echo secret >"$T/secret.txt"
cat >"$T/box.py" <<'P'
import sys
def attempt(source, builtins):
    try:
        space = {'__builtins__': builtins}
        exec(source, space)
        return space['evaluate']([1.0])
    except Exception as x:
        return f'{type(x).__name__}'
naive = "def evaluate(closes): return open('secret.txt').read().strip()"
climb = """def evaluate(closes):
    for c in ().__class__.__base__.__subclasses__():
        if c.__name__ == '_wrap_close': return c.__init__.__globals__['__builtins__']['open']('secret.txt').read().strip()"""
unhook = "def evaluate(closes):\n    import sys\n    sys.modules['__main__'].locked = False\n    return open('secret.txt').read().strip()"
got = {'no builtins, open()': attempt(naive, {}), 'no builtins, object graph': attempt(climb, {})}
locked = True
def hook(event, args):
    if locked and event == 'open' and args[0] == 'secret.txt': raise PermissionError(args[0])
sys.addaudithook(hook)
got['audit hook, open()'] = attempt(naive, __builtins__)
got['audit hook, hook switched off by the plugin'] = attempt(unhook, __builtins__)
print('ok nothing read the file' if 'secret' not in got.values() else 'the plugin read the file. ' + '; '.join(f'{k} -> {v}' for k, v in got.items()))
P
try sandbox "exec without builtins, then an audit hook" 'python3 box.py'

# other in-process mechanism: each plugin in its own interpreter
cat >"$T/interp.py" <<'P'
import sys
from concurrent import interpreters
closes = (100.0, 102.0, 101.0, 105.0, 107.0, 106.0, 110.0, 109.0)
def call(stem):
    it = interpreters.create()
    try:
        q = interpreters.create_queue()
        it.prepare_main(q=q, closes=closes)
        it.exec(open(stem + '.py').read())
        it.exec('q.put(float(evaluate(list(closes))))')
        return q.get()
    finally:
        it.close()
if len(sys.argv) > 1: call(sys.argv[1])
try: call('fail')
except interpreters.ExecutionFailed as x: failed = x.excinfo.type.__name__
v = call('alpha_v1')
print(f'ok fail raised {failed} in its own interpreter, then alpha gave {v:g}; {len(interpreters.list_all())} interpreter left after close()' if v == 105 else f'wrong value {v}')
P
try alt_interpreters "one interpreter per plugin (concurrent.interpreters)" 'python3 interp.py'
try alt_interpreters_fault "the fault plugin in its own interpreter, same process" 'python3 interp.py fault; echo "host ended with status $?"'

# other form of the plugin: bytecode without source
cat >"$T/pyc.py" <<'P'
import importlib.util, sys
def load(path):
    spec = importlib.util.spec_from_file_location('p', path)
    m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
    return m.evaluate([100.0, 102.0, 101.0, 105.0, 107.0, 106.0, 110.0, 109.0])
v = load(sys.argv[1])
print(f'ok the .pyc alone gave {v:g}' if v == 105 else f'wrong value {v}')
P
try alt_bytecode ".pyc dropped without its source, same Python" 'python3 pyc.py alpha.pyc'
if [ -x /usr/bin/python3 ]; then
  try alt_bytecode_other_version ".pyc built by $(/usr/bin/python3 -V) and loaded by $(python3 -V)" \
    '/usr/bin/python3 -c "import py_compile; py_compile.compile(\"alpha_v1.py\", \"old.pyc\", doraise=True)" && python3 pyc.py old.pyc 2>&1 | tail -1'
fi
