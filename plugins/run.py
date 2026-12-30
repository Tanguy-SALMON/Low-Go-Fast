#!/usr/bin/env python3
"""Driver of the plugin test (SPEC.md). Same checks for every language.
  run.py test <lang>...      build + functional tests + cousins, writes <lang>/result.json   (any Mac)
  run.py measure <lang>...   load, call and memory figures, writes <lang>/measure.json        (the bench Mac, after a build)
  run.py merge               all languages into plugins/results.json"""
import ctypes, json, os, pathlib, queue, shutil, signal, statistics, subprocess, sys, threading, time

ROOT = pathlib.Path(__file__).resolve().parent
CLOSES = [100, 102, 101, 105, 107, 106, 110, 109]
MEAN, SPREAD, HIGH = 105.0, 9.0, 110.0
libc = ctypes.CDLL(None)
# A desktop app that starts this script can leave its crash handler on us; children inherit it and then hang on a fault instead of dying.
libc.task_set_exception_ports(ctypes.c_uint.in_dll(libc, 'mach_task_self_'), 0x7fe, 0, 1, 5)


def memory(pid):
    """(resident, physical footprint) in bytes, from proc_pid_rusage."""
    buf = (ctypes.c_uint64 * 64)()
    if libc.proc_pid_rusage(pid, 0, ctypes.byref(buf)) != 0:
        raise RuntimeError(f'no memory figures for {pid}')
    return buf[8], buf[9]


class Lang:
    def __init__(self, name):
        self.name, self.dir, self.out = name, ROOT / name, ROOT / 'out' / name
        self.meta = json.loads((self.dir / 'meta.json').read_text())
        self.ext = self.meta['ext']
        self.env = dict(os.environ, OUT=str(self.out))

    def sh(self, script, *args, timeout=900):
        return subprocess.run(['bash', '-c', f'. "{ROOT}/env.sh"; {script}', 'sh', *map(str, args)], cwd=self.dir, env=self.env,
                              capture_output=True, text=True, errors='replace', timeout=timeout)

    def make(self, *args):
        r = self.sh('exec bash ./make.sh "$@"', *args)
        if r.returncode:
            raise RuntimeError(f'make.sh {" ".join(map(str, args))}: {(r.stderr + r.stdout).strip()[-1500:]}')

    def source(self, stem):
        return next((self.dir / 'plugins').glob(stem + '.*'))

    def build(self):
        shutil.rmtree(self.out, ignore_errors=True)
        built, fleet, proc = (self.out / d for d in ('built', 'fleet', 'proc'))
        for d in (built, fleet, proc, self.out / 'plugcopy'):
            d.mkdir(parents=True)
        self.make('host')
        times = []
        for stem in ('alpha_v1', 'alpha_v2', 'beta', 'first', 'fail', 'fault'):
            d = built / stem  # the file must be called alpha for both versions, and some languages put the name in the file
            d.mkdir()
            self.make('plugin', self.source(stem), d / (stem.split('_')[0] + self.ext))
        alpha = built / 'alpha_v1' / ('alpha' + self.ext)
        for _ in range(3):
            t0 = time.perf_counter()
            self.make('plugin', self.source('alpha_v1'), alpha)
            times.append(time.perf_counter() - t0)
        for i in range(100):  # copies when the language allows it, separate builds when two plugins cannot share a file
            dst = fleet / f'p{i:03d}{self.ext}'
            self.make('plugin', self.source('alpha_v1'), dst) if self.meta.get('unique') else shutil.copy2(alpha, dst)
        for stem in ('alpha_v1', 'fault'):
            self.make('proc', self.source(stem), proc / stem)
        return {'build_s': round(statistics.median(times), 3), 'size_bytes': alpha.stat().st_size,
                'build_step': self.meta.get('build_step', True)}

    def plugin(self, stem):
        return self.out / 'built' / stem / (stem.split('_')[0] + self.ext)

    def host(self, *args):
        return Host(self, args)


class Host:
    def __init__(self, lang, args):
        self.log, self.q = [], queue.Queue()
        self.p = subprocess.Popen(['bash', '-c', f'. "{ROOT}/env.sh"; exec "$OUT/host" "$@"', 'sh', *map(str, args)], cwd=lang.out, env=lang.env,
                                  stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors='replace')
        threading.Thread(target=self._read, daemon=True).start()

    def _read(self):
        for line in self.p.stdout:
            self.log.append(line.rstrip('\n'))
            self.q.put(line.rstrip('\n'))
        self.q.put(None)

    def wait(self, ok, timeout=20):
        """next line satisfying ok, or None when the host ends or time is over"""
        end = time.monotonic() + timeout
        while (left := end - time.monotonic()) > 0:
            try:
                line = self.q.get(timeout=left)
            except queue.Empty:
                return None
            if line is None:
                self.q.put(None)
                return None
            if ok(line):
                return line
        return None

    def tick(self, timeout=20, **want):
        def ok(line):
            if line.split(' ')[0] != 'tick':
                return False
            try:
                got = {k: float(v) for k, v in (x.split('=') for x in line.split()[1:])}
            except ValueError:
                return False
            return got.keys() == want.keys() and all(abs(got[k] - v) < 1e-9 for k, v in want.items())
        return self.wait(ok, timeout)

    def ending(self):
        try:
            rc = self.p.wait(5)
        except subprocess.TimeoutExpired:
            return 'host still running'
        return f'host killed by {signal.Signals(-rc).name}' if rc < 0 else f'host ended with status {rc}'

    def go(self):
        self.p.stdin.write('\n')
        self.p.stdin.flush()

    def close(self):
        self.p.kill()
        self.p.wait()

    def tail(self, n=6):
        return ' | '.join(x[:200] for x in self.log[-n:])


def put(src, dst):
    """arrive by rename, so that the host never sees half a file"""
    tmp = dst.with_name('.incoming')
    shutil.copy2(src, tmp)
    os.utime(tmp)
    os.replace(tmp, dst)


def functional(lang):
    cells, box = {}, lang.out / 'watched'

    def cell(key, ok, evidence):
        cells[key] = {'status': 'works' if ok else 'fails', 'evidence': evidence}
        print(f'  {key:16} {cells[key]["status"]:6} {evidence[:170]}', flush=True)
        return ok

    def fresh(*stems):
        shutil.rmtree(box, ignore_errors=True)
        box.mkdir()
        for s in stems:
            put(lang.plugin(s), box / lang.plugin(s).name)
        return lang.host('watch', box)

    e = lang.ext
    h = fresh('alpha_v1')
    try:
        got = h.tick(alpha=MEAN)
        cell('load', got, got or f'{h.ending()}: {h.tail()}')
        put(lang.plugin('beta'), box / ('beta' + e))
        got = h.tick(alpha=MEAN, beta=HIGH)
        cell('drop', got, f'beta dropped in, then: {got}' if got else f'{h.ending()}: {h.tail()}')
        put(lang.plugin('alpha_v2'), box / ('alpha' + e))
        got = h.tick(alpha=SPREAD, beta=HIGH)
        cell('replace_same', got, f'alpha replaced under the same name, then: {got}' if got else f'{h.ending()}: {h.tail()}')
        # a new version under a new name: beta leaves, gamma (the second version of alpha, or its own build) arrives
        gamma = lang.out / 'built' / ('gamma' + e)
        lang.make('plugin', lang.source('alpha_v2'), gamma) if lang.meta.get('unique') else shutil.copy2(lang.plugin('alpha_v2'), gamma)
        (box / ('beta' + e)).unlink()
        got = h.wait(lambda s: s.startswith('tick') and 'beta=' not in s)
        cell('remove', got, f'beta removed, then: {got}' if got else f'{h.ending()}: {h.tail()}')
        put(gamma, box / ('gamma' + e))
        got = h.wait(lambda s: s.startswith('tick') and any(x.startswith('gamma=') and abs(float(x[6:]) - SPREAD) < 1e-9 for x in s.split()))
        cell('replace_new', got, f'new version dropped as gamma, then: {got}' if got else f'{h.ending()}: {h.tail()}')
        put(lang.plugin('beta'), box / ('beta' + e))  # the removed file comes back
        got = h.wait(lambda s: s.startswith('tick') and 'beta=110' in s.replace('110.0', '110').split())
        cell('put_back', got, f'removed file dropped in again, then: {got}' if got else f'{h.ending()}: {h.tail()}')
    finally:
        h.close()

    for key in ('fail', 'fault'):
        h = fresh('alpha_v1')
        try:
            h.tick(alpha=MEAN)
            put(lang.plugin(key), box / (key + e))
            seen = h.wait(lambda s: s.startswith((f'error {key}', f'loadfail {key}')))
            put(lang.plugin('beta'), box / ('beta' + e))  # alive means: still loads and calls others afterwards
            got = h.tick(alpha=MEAN, beta=HIGH) if seen else None
            cell('survive_' + key, got, f'{seen[:300]}; then {got}' if got else f'{h.ending()}: {h.tail()}')
        finally:
            h.close()

    h = fresh('alpha_v1')
    try:
        h.tick(alpha=MEAN)
        shutil.copyfile(lang.plugin('alpha_v2'), box / ('alpha' + e))  # same inode, as cp does
        got = h.tick(alpha=SPREAD, timeout=8)
        cell('overwrite', got, f'cp onto the loaded file, then: {got}' if got else f'cp onto the loaded file: {h.ending()}: {h.tail(3)}')
    finally:
        h.close()

    h = lang.host('proc', lang.out / 'proc/alpha_v1', lang.out / 'proc/fault')
    try:
        first = h.wait(lambda s: s.startswith('value'))
        survived = h.wait(lambda s: s.startswith('survived'))
        again = h.wait(lambda s: s.startswith('value'))
        ok = first and survived and again and all(abs(float(x.split()[1]) - MEAN) < 1e-9 for x in (first, again))
        cell('process', ok, f'{first}; faulty child: {survived}; {again}' if ok else f'{h.ending()}: {h.tail()}')
    finally:
        h.close()

    cells.update(cycles(lang, quiet=False))
    return cells


def mapped(pid):
    """plugin files still mapped in the process"""
    out = subprocess.run(['lsof', '-p', str(pid)], capture_output=True, text=True, errors='replace').stdout
    return sum(('/fleet/' in x or '/plugcopy/' in x) and ' txt ' in x for x in out.splitlines())


def marks(lang, mode, labels):
    h, got = lang.host(mode, lang.out / 'fleet'), {}
    try:
        for label in labels:
            if not h.wait(lambda s: s == 'mark ' + label, 600):
                raise RuntimeError(f'{mode}: no mark {label}: {h.ending()}: {h.tail()}')
            time.sleep(.3)
            rss, foot = memory(h.p.pid)
            got[label] = {'rss': rss, 'footprint': foot, 'mapped': mapped(h.p.pid)}
            h.go()
        total = h.wait(lambda s: s.startswith('sum '))
        n = {'cycles': 1010, 'many': 100}[mode]
        if not total or abs(float(total.split()[1]) - n * MEAN) > 1e-3:
            raise RuntimeError(f'{mode}: wrong sum {total}, wanted {n * MEAN}')
        return got
    finally:
        h.close()


def cycles(lang, quiet=True):
    """T4: is the memory given back? Compared with what the same 100 plugins cost when kept."""
    try:
        many, cyc = marks(lang, 'many', ['empty', 'loaded']), marks(lang, 'cycles', ['warm', 'c100', 'c1000'])
    except RuntimeError as x:
        res = {'status': 'fails', 'evidence': str(x)}
    else:
        grow = lambda a, b, k: b[k] - a[k]
        held = grow(many['empty'], many['loaded'], 'footprint')
        g100, g900 = grow(cyc['warm'], cyc['c100'], 'footprint'), grow(cyc['c100'], cyc['c1000'], 'footprint')
        left = cyc['c1000']['mapped']
        # freed: no file left mapped, and 900 further cycles cost under a tenth of what 900 kept plugins would
        ok = left == 0 and g900 < max(.1 * 9 * held, 512 * 1024)
        kb = lambda b: f'{b / 1024:+,.0f} KB'
        res = {'status': 'works' if ok else 'fails',
               'evidence': f'100 load/unload cycles: {kb(g100)}; 900 more: {kb(g900)}; plugin files still mapped: {left}. The same 100 plugins kept loaded: {kb(held)}',
               'held_100_footprint': held, 'held_100_rss': grow(many['empty'], many['loaded'], 'rss'),
               'growth_100': g100, 'growth_next_900': g900, 'still_mapped': left}
    if not quiet:
        print(f'  {"memory_freed":16} {res["status"]:6} {res["evidence"][:220]}', flush=True)
    return {'memory_freed': res}


def cousins(lang):
    """cousins.sh prints: capability <TAB> works|fails <TAB> evidence"""
    r, got = lang.sh('exec bash ./cousins.sh'), {}
    for line in r.stdout.splitlines():
        p = line.split('\t')
        if len(p) == 3 and p[1] in ('works', 'fails'):
            got[p[0]] = {'status': p[1], 'evidence': p[2]}
            print(f'  {p[0]:16} {p[1]:6} {p[2][:170]}', flush=True)
    return got


def host_info():
    s = lambda *a: subprocess.run(a, capture_output=True, text=True).stdout.strip()
    return {'cpu': s('sysctl', '-n', 'machdep.cpu.brand_string'), 'macos': s('sw_vers', '-productVersion'), 'load_before': os.getloadavg()[0]}


def test(name):
    lang = Lang(name)
    print(name, flush=True)
    res = {'machine': host_info(), 'build': lang.build()}
    res['cells'] = functional(lang)
    res['cousins'] = cousins(lang)
    (lang.dir / 'result.json').write_text(json.dumps(res, indent=1, ensure_ascii=False).replace(str(pathlib.Path.home()), '~') + '\n')


def measure(name):
    lang = Lang(name)
    runs = []
    for i in range(4):  # the first run meets files macOS has never checked: that is the cold figure
        h = lang.host('bench', lang.out / 'fleet', lang.plugin('first'))
        try:
            lines = [h.wait(lambda s, k=k: s.startswith(k), 300) for k in ('load_us', 'static_ns', 'call_ns')]
            if not all(lines):
                raise RuntimeError(f'bench: {h.ending()}: {h.tail()}')
            runs.append([float(x.split()[1]) for x in lines])
        finally:
            h.close()
    h = lang.host('proc', lang.out / 'proc/alpha_v1', lang.out / 'proc/fault')
    try:
        proc = h.wait(lambda s: s.startswith('proc_us'), 120)
    finally:
        h.close()
    med = lambda i: round(statistics.median(r[i] for r in runs[1:]), 3)
    res = {'machine': host_info(), 'load_us_first_seen': round(runs[0][0], 1), 'load_us': med(0), 'static_ns': med(1), 'call_ns': med(2),
           'process_call_us': round(float(proc.split()[1]), 2) if proc else None, 'memory': cycles(lang)['memory_freed']}
    (lang.dir / 'measure.json').write_text(json.dumps(res, indent=1) + '\n')
    print(name, json.dumps(res), flush=True)


def merge():
    out = {}
    for d in sorted(p.parent for p in ROOT.glob('*/meta.json')):
        load = lambda f: json.loads((d / f).read_text()) if (d / f).exists() else None
        out[d.name] = {'meta': load('meta.json'), 'result': load('result.json'), 'measure': load('measure.json')}
    (ROOT / 'results.json').write_text(json.dumps(out, indent=1, ensure_ascii=False) + '\n')
    print('merged', len(out))


if __name__ == '__main__':
    if len(sys.argv) < 2 or sys.argv[1] not in ('test', 'measure', 'merge') or (sys.argv[1] != 'merge' and len(sys.argv) < 3):
        sys.exit(__doc__)
    if sys.argv[1] == 'merge':
        merge()
    else:
        for n in sys.argv[2:]:
            {'test': test, 'measure': measure}[sys.argv[1]](n)
