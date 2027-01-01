import os, shutil, subprocess, time, statistics
B = os.path.expanduser('~/BenchLanguages/brr'); OUT = B + '/out'
PROJ = {'bt': None, 'rg': 'crates/matcher/src/lib.rs', 'ra': 'crates/stdx/src/lib.rs'}
TUNED = {'RUSTC_BOOTSTRAP': '1', 'CARGO_PROFILE_DEV_DEBUG': 'line-tables-only', 'RUSTFLAGS': '-Zunstable-options --jobs-frontend=8'}
BRR = {'BRR_CC_DIR': ''}
CLAIM = {'official': ('cargo', 'dev', {}), 'tuned': ('cargo', 'dev', TUNED),
         'brr-compiler-plain': ('cargo', 'dev', dict(TUNED, RUSTC=OUT + '/rustc/bin/rustc')),
         'brr': ('brr', 'dev', BRR), 'brr-llvm': ('brr', 'dev', dict(BRR, BRR_BACKEND='llvm'))}
O3 = {'CARGO_PROFILE_DEV_OPT_LEVEL': '3'}
BT = {'official-release': ('cargo', 'release', {}), 'official-dev0': ('cargo', 'dev', {}), 'official-dev3': ('cargo', 'dev', O3),
      'brr-cranelift-0': ('brr', 'dev', BRR), 'brr-cranelift-3': ('brr', 'dev', dict(BRR, **O3)), 'brr-llvm-3': ('brr', 'dev', dict(BRR, BRR_BACKEND='llvm', **O3))}
def env(extra): return dict(os.environ, PATH=B + '/stable/bin:' + os.environ['PATH'], CARGO_HOME=B + '/cargo-home', **extra)
def run(p, name, V, cmd):
    tool, profile, e = V[name]; a = [B + '/stable/bin/cargo' if tool == 'cargo' else OUT + '/brr', cmd] + (['--release'] if profile == 'release' else [])
    t = time.perf_counter()
    r = subprocess.run(a, cwd=f'{B}/proj/{p}', env=env(dict(e, CARGO_TARGET_DIR=f'{B}/tg/{p}-{name}')), capture_output=True, text=True)
    if r.returncode: print('FAILED', p, name, cmd, r.stderr[-1500:], flush=True); raise SystemExit(1)
    return time.perf_counter() - t
res = {}
def keep(*k, t): res.setdefault(k, []).append(t); print(*k, round(t, 2), 'load', round(os.getloadavg()[0], 1), flush=True)
for p, f in PROJ.items():
    V = BT if p == 'bt' else CLAIM
    subprocess.run([B + '/stable/bin/cargo', 'fetch', '-q'], cwd=f'{B}/proj/{p}', env=env({}), check=True)
    for i in range(3):
        for v in V:
            shutil.rmtree(f'{B}/tg/{p}-{v}', ignore_errors=True); keep(p, v, 'full', t=run(p, v, V, 'build'))
    if not f: continue
    path = f'{B}/proj/{p}/{f}'; src = open(path).read()
    def edit(lines, val):
        open(path, 'w').write(src + ''.join(f'\n#[allow(dead_code)]\nfn brr_probe_{i}() -> u32 {{ 1 }}' for i in range(lines)) + f'\n#[allow(dead_code)]\nfn brr_edit() -> u32 {{ {val} }}\n')
    try:
        edit(0, 0)
        for v in V: run(p, v, V, 'build'); run(p, v, V, 'check')
        for i in range(1, 6):
            for v in V:
                edit(i, 0); keep(p, v, 'add-line', t=run(p, v, V, 'build'))
                edit(i, i); keep(p, v, 'in-line', t=run(p, v, V, 'build'))
                edit(i, 100 + i); run(p, v, V, 'check'); edit(i, 200 + i); keep(p, v, 'check', t=run(p, v, V, 'check'))
    finally:
        open(path, 'w').write(src)
print('\nproject step variant median_s speedup_vs_first')
for (p, v, s), t in res.items():
    first = next(iter(BT if p == 'bt' else CLAIM))
    print(p, s, v, round(statistics.median(t), 2), round(statistics.median(res[(p, first, s)]) / statistics.median(t), 2))
