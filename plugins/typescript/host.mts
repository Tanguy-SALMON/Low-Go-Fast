// Plugin host on Node.js: import() of a TypeScript ES module. Contract and modes: ../SPEC.md
// PLUGIN_EXT=.cts runs the same host on CommonJS plugins, loaded with require() (alt_require in cousins.sh)
import { spawn } from 'node:child_process';
import { readdirSync, readSync, statSync, writeSync } from 'node:fs';
import { createRequire, stripTypeScriptTypes } from 'node:module';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { createInterface } from 'node:readline';
import { setImmediate as turn, setTimeout as sleep } from 'node:timers/promises';
import { setFlagsFromString } from 'node:v8';

type Evaluate = (closes: Float64Array) => number;
const EXT = process.env.PLUGIN_EXT ?? '.mts';
const closes = new Float64Array([100, 102, 101, 105, 107, 106, 110, 109]);
const say = (line: string) => writeSync(1, line + '\n'); // console.log is asynchronous on a pipe
const oneLine = (e: unknown) => String(e).replace(/\s+/g, ' ');
const list = (dir: string) => readdirSync(dir).filter((f) => f.endsWith(EXT) && !f.startsWith('.')).sort();
const median = (t: number[]) => t.sort((a, b) => a - b)[t.length >> 1];

let version = 0;
async function load(path: string): Promise<Evaluate> {
  let plugin;
  if (EXT === '.cts') {
    const require = createRequire(import.meta.url); // a new one each time: a shared one keeps every module it loaded in its children
    try { plugin = require(path); } finally { delete require.cache[path]; } // then dropping the function is the unload
  } else {
    plugin = await import(`${pathToFileURL(path)}?v=${++version}`); // modules are cached by URL: without a new query the old code comes back
  }
  if (typeof plugin.evaluate !== 'function') throw new TypeError('no exported function evaluate');
  return plugin.evaluate;
}

async function watch(dir: string) {
  const all = new Map<string, { stamp: string; evaluate?: Evaluate }>();
  for (let last = '', first = true; ; first = false) {
    const seen = new Set<string>();
    for (const file of list(dir)) {
      const path = join(dir, file), name = file.slice(0, -EXT.length), st = statSync(path, { bigint: true, throwIfNoEntry: false });
      if (!st) continue;
      seen.add(name);
      const stamp = `${st.ino} ${st.mtimeNs} ${st.size}`;
      if (all.get(name)?.stamp === stamp) continue;
      try {
        all.set(name, { stamp, evaluate: await load(path) });
        say(`load ${name}`);
      } catch (e) {
        all.set(name, { stamp });
        say(`loadfail ${name} ${oneLine(e)}`);
      }
    }
    for (const name of all.keys()) if (!seen.has(name)) { all.delete(name); say(`unload ${name}`); }
    let line = 'tick';
    for (const name of [...all.keys()].sort()) {
      const p = all.get(name)!;
      if (!p.evaluate) continue;
      try { line += ` ${name}=${p.evaluate(closes)}`; } catch (e) { p.evaluate = undefined; say(`error ${name} ${oneLine(e)}`); }
    }
    if (line !== last) say(last = line);
    if (first) say('ready');
    await sleep(50);
  }
}

async function mark(label: string) {
  for (let i = 0; i < 3; i++) { gc!({ type: 'major', execution: 'sync', flavor: 'last-resort' }); await turn(); } // finalizers run between two turns of the event loop
  say(`mark ${label}`);
  if (!readSync(0, Buffer.alloc(64))) process.exit(1);
}
async function cycles(fleet: string[]) {
  let sum = 0;
  const round = async (paths: string[]) => { for (const p of paths) sum += (await load(p))(closes); };
  for (let i = 0; i < 10; i++) await round(fleet.slice(0, 1));
  await mark('warm'); await round(fleet);
  await mark('c100'); for (let r = 0; r < 9; r++) await round(fleet);
  await mark('c1000'); say(`sum ${sum}`);
}
async function many(fleet: string[]) {
  stripTypeScriptTypes('let x: number'); // node loads its TypeScript parser at first use: part of the host, not of the first plugin
  await mark('empty');
  const kept: Evaluate[] = [];
  for (const p of fleet) kept.push(await load(p));
  let sum = 0;
  for (const evaluate of kept) sum += evaluate(closes);
  await mark('loaded');
  for (const evaluate of kept) sum += evaluate(closes) - evaluate(closes); // still used here, so not collected before the checkpoint
  say(`sum ${sum}`);
}

const firstStatic: Evaluate = (c) => c[0];
let sink = 0;
// the same loop twice, as V8 specialises a loop on the function it has seen
function staticPerCall() {
  let best = Infinity;
  for (let rep = 0; rep < 5; rep++) {
    let n = 0, t = 0, sum = 0;
    const t0 = performance.now();
    do { for (let i = 0; i < 1e6; i++) { closes[0] = i; sum += firstStatic(closes); } n += 1e6; t = performance.now() - t0; } while (t < 100);
    sink += sum;
    best = Math.min(best, t * 1e6 / n);
  }
  return best;
}
function pluginPerCall(evaluate: Evaluate) {
  let best = Infinity;
  for (let rep = 0; rep < 5; rep++) {
    let n = 0, t = 0, sum = 0;
    const t0 = performance.now();
    do { for (let i = 0; i < 1e6; i++) { closes[0] = i; sum += evaluate(closes); } n += 1e6; t = performance.now() - t0; } while (t < 100);
    sink += sum;
    best = Math.min(best, t * 1e6 / n);
  }
  return best;
}
async function bench(fleet: string[], first: string) {
  const us: number[] = [];
  for (const p of fleet) { const t0 = performance.now(); sink += (await load(p))(closes); us.push((performance.now() - t0) * 1000); }
  say(`load_us ${median(us).toFixed(3)}`);
  // V8 would inline both functions into their loop and leave no call to measure
  for (const f of ['--no-maglev-inlining', '--no-turbo-inlining']) setFlagsFromString(f);
  say(`static_ns ${staticPerCall().toFixed(3)}`);
  say(`call_ns ${pluginPerCall(await load(first)).toFixed(3)}`);
  if (Number.isNaN(sink)) say('loadfail bench NaN');
}

function start(exe: string) {
  const child = spawn(exe, { stdio: ['pipe', 'pipe', 'ignore'] });
  child.stdin.on('error', () => {}); // writing to a dead child: its end is reported by 'exit'
  const lines = createInterface({ input: child.stdout })[Symbol.asyncIterator]();
  const ended = new Promise<string>((done) => {
    child.on('error', (e) => done(oneLine(e)));
    child.on('exit', (code, signal) => done(signal ? `child ended by signal ${signal}` : `child ended with status ${code}`));
  });
  const ask = async () => {
    child.stdin.write(closes.join(' ') + '\n');
    const { value, done } = await lines.next();
    return done ? undefined : Number(value);
  };
  return { child, ask, ended };
}
async function proc(goodExe: string, badExe: string) {
  const good = start(goodExe), t: number[] = [];
  say(`value ${await good.ask()}`);
  for (let i = 0; i < 2000; i++) { const t0 = performance.now(); await good.ask(); t.push((performance.now() - t0) * 1000); }
  say(`proc_us ${median(t).toFixed(3)}`);
  const bad = start(badExe), v = await bad.ask();
  say(`survived ${v === undefined ? await bad.ended : `it answered ${v}`}`);
  say(`value ${await good.ask()}`);
  good.child.stdin.end();
}

const [mode, a, b] = process.argv.slice(2);
const fleet = () => list(a).map((f) => resolve(a, f));
switch (mode) {
  case 'watch': await watch(resolve(a)); break;
  case 'cycles': await cycles(fleet()); break;
  case 'many': await many(fleet()); break;
  case 'bench': await bench(fleet(), resolve(b)); break;
  case 'proc': await proc(a, b); break;
  default: process.exit(2);
}
