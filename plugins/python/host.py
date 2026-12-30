#!/usr/bin/env python3
"""Plugin host in Python: importlib, one module per file. Contract and modes: ../SPEC.md"""
import gc, importlib.util, os, statistics, subprocess, sys, time

EXT = '.py'
CLOSES = [100.0, 102.0, 101.0, 105.0, 107.0, 106.0, 110.0, 109.0]
# a cached .pyc is matched by size and whole-second date: a same-size edit within the second would load the old code
sys.dont_write_bytecode = True


def say(*words):
    print(*words, flush=True)


def reason(x):
    return ' '.join(f'{type(x).__name__}: {x}'.split())


def load(path):
    """the module of a file; the prefix keeps a plugin called json.py from replacing the real json"""
    name = 'plugin_' + os.path.basename(path).removesuffix(EXT)
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    try:
        spec.loader.exec_module(module)
        if not callable(getattr(module, 'evaluate', None)):
            raise ImportError('no function evaluate')
    except BaseException:
        del sys.modules[name]
        raise
    return module


def unload(module):
    del sys.modules[module.__name__]


def listing(folder):
    return sorted(e.path for e in os.scandir(folder) if e.name.endswith(EXT) and not e.name.startswith('.'))


def watch(folder):
    known, last, first = {}, None, True  # name -> [stamp, module or None]
    while True:
        seen, freed = set(), False
        for path in listing(folder):
            try:
                st = os.stat(path)
            except FileNotFoundError:
                continue
            name, stamp = os.path.basename(path).removesuffix(EXT), (st.st_ino, st.st_mtime_ns, st.st_size)
            seen.add(name)
            old = known.get(name)
            if old and old[0] == stamp:
                continue
            if old and old[1]:
                unload(old[1])
                freed = True
            known[name] = [stamp, None]
            try:
                known[name][1] = load(path)
                say('load', name)
            except (Exception, SystemExit) as x:  # SystemExit: a plugin calling sys.exit() must not end the host
                say('loadfail', name, reason(x))
        for name in known.keys() - seen:
            if module := known.pop(name)[1]:
                unload(module)
                freed = True
            say('unload', name)
        old = module = entry = None  # names of the last pass would keep an unloaded module alive
        if freed:
            gc.collect()  # a module and its functions refer to each other: only the cycle collector frees them
        line = 'tick'
        for name, entry in sorted(known.items()):
            if entry[1]:
                try:
                    line += f' {name}={float(entry[1].evaluate(CLOSES[:])):.10g}'
                except (Exception, SystemExit) as x:
                    say('error', name, reason(x))
                    unload(entry[1])
                    entry[1] = None
        if line != last:
            say(line)
            last = line
        if first:
            say('ready')
            first = False
        time.sleep(.05)


def mark(label):
    say('mark', label)
    if not sys.stdin.readline():
        sys.exit(1)


def once(path):
    module = load(path)
    value = module.evaluate(CLOSES)
    unload(module)
    del module
    gc.collect()
    return value


def cycles(folder):
    fleet = listing(folder)
    total = sum(once(fleet[0]) for _ in range(10))
    mark('warm')
    total += sum(once(p) for p in fleet)
    mark('c100')
    total += sum(once(p) for _ in range(9) for p in fleet)
    mark('c1000')
    say(f'sum {total:.6f}')


def many(folder):
    fleet = listing(folder)
    mark('empty')
    kept = [load(p) for p in fleet]
    total = sum(m.evaluate(CLOSES) for m in kept)
    mark('loaded')
    say(f'sum {total:.6f}')


def first_static(closes):
    return closes[0]


def per_call(fn):
    best, closes, sink, x = float('inf'), CLOSES[:], 0.0, 0.0
    for _ in range(5):
        n, t0, t = 0, time.perf_counter_ns(), 0
        while t < 100_000_000:
            for _ in range(100_000):
                x += 1.0
                closes[0] = x
                sink += fn(closes)
            n += 100_000
            t = time.perf_counter_ns() - t0
        best = min(best, t / n)
    assert sink > 0
    return best


def bench(folder, first):
    times = []
    for path in listing(folder):
        t0 = time.perf_counter_ns()
        module = load(path)
        module.evaluate(CLOSES)
        times.append(time.perf_counter_ns() - t0)
        unload(module)
    say(f'load_us {statistics.median(times) / 1000:.3f}')
    fn = load(first).evaluate
    say(f'static_ns {per_call(first_static):.3f}')
    say(f'call_ns {per_call(fn):.3f}')


def start(program):
    return subprocess.Popen([program], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)


def ask(child):
    """the answer, or None when the child is gone"""
    try:
        child.stdin.write(' '.join(map(repr, CLOSES)) + '\n')
        child.stdin.flush()
    except BrokenPipeError:
        return None
    line = child.stdout.readline()
    return float(line) if line else None


def proc(good, bad):
    child, times = start(good), []
    say(f'value {ask(child):.10g}')
    for _ in range(2000):
        t0 = time.perf_counter_ns()
        ask(child)
        times.append(time.perf_counter_ns() - t0)
    say(f'proc_us {statistics.median(times) / 1000:.3f}')
    faulty = start(bad)
    if ask(faulty) is None:
        rc = faulty.wait()
        say('survived child ended', f'by signal {-rc}' if rc < 0 else f'with status {rc}')
    say(f'value {ask(child):.10g}')
    child.stdin.close()
    child.wait()


if __name__ == '__main__':
    {'watch': watch, 'cycles': cycles, 'many': many, 'bench': bench, 'proc': proc}[sys.argv[1]](*sys.argv[2:])
