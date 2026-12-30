// the capability tests of cousins.sh that run inside Node: node cousins.mts <test> [argument]
import { writeFileSync } from 'node:fs';
import { Session } from 'node:inspector';
import { createRequire, stripTypeScriptTypes } from 'node:module';
import { join, resolve } from 'node:path';
import { setImmediate as turn } from 'node:timers/promises';
import { pathToFileURL } from 'node:url';
import { Worker } from 'node:worker_threads';

const closes = Float64Array.from(process.env.CLOSES!.split(','), Number);
const plugin = (name: string) => resolve('plugins', name + '.mts');
const [test, arg, ext] = process.argv.slice(2);

/** runs code in a worker where `evaluate` is the plugin's, returns what it posted, or how it failed */
function inWorker(path: string, code: string, execArgv?: string[]): Promise<string> {
  const body = `const { parentPort, workerData } = require('node:worker_threads');
    import(workerData.url).then(({ evaluate }) => parentPort.postMessage(String(${code})));`;
  return new Promise((done) => {
    let got = '';
    new Worker(body, { eval: true, execArgv, workerData: { url: pathToFileURL(path).href, closes } })
      .on('message', (m) => { got = m; }).on('error', (e) => { got = String(e); }).on('exit', (c) => done(got || `exit ${c}`));
  });
}

const tests: Record<string, () => Promise<void>> = {
  async hot_code() {
    const file = join(arg, 'hot.mts'), session = new Session(), scripts: { url: string; scriptId: string }[] = [];
    writeFileSync(file, 'let calls: number = 0; export function step(): string { return `v1 call ${++calls}`; }');
    session.connect();
    session.on('Debugger.scriptParsed', (m) => scripts.push(m.params));
    session.post('Debugger.enable');
    const { step } = await import(pathToFileURL(file).href);
    step();
    const { scriptId } = scripts.find((s) => s.url.endsWith('/hot.mts'))!;
    session.post('Debugger.getScriptSource', { scriptId }, (_, r) =>
      session.post('Debugger.setScriptSource', { scriptId, scriptSource: r.scriptSource.replace('v1', 'v2') }, (e) => { if (e) console.log(e.message); }));
    const now = step();
    console.log(now === 'v2 call 2' ? 'ok code replaced, counter kept' : `still ${now}`);
  },
  async eval() {
    const text = 'export function evaluate(c: Float64Array): number { let s: number = 0; for (const x of c) s += x; return s / c.length; }';
    const { evaluate } = await import('data:text/javascript,' + encodeURIComponent(stripTypeScriptTypes(text)));
    console.log(evaluate(closes) === 105 ? 'ok text run in-process gave 105' : 'wrong value');
  },
  async sandbox() {
    const spy = join(arg, 'spy.mts'), target = resolve('meta.json');
    writeFileSync(spy, `import { readFileSync } from 'node:fs';
      export function evaluate(path: string): string { try { return 'read ' + readFileSync(path).length + ' bytes'; } catch (e: any) { return e.code; } }`);
    const code = `evaluate(${JSON.stringify(target)})`;
    const free = await inWorker(spy, code), jailed = await inWorker(spy, code, ['--permission', `--allow-fs-read=${spy}`]);
    console.log(free.startsWith('read') && jailed === 'ERR_ACCESS_DENIED' ? `ok without the flags the plugin ${free}, with them it gets ${jailed}` : `free: ${free}; jailed: ${jailed}`);
  },
  async c_callback() {
    const { dlopen, toArrayBuffer } = await import('node:ffi');
    const { evaluate } = await import(pathToFileURL(plugin('alpha_v1')).href);
    const { lib, functions } = dlopen(arg, { run: { arguments: ['pointer'], return: 'double' } });
    const pointer = lib.registerCallback({ arguments: ['pointer', 'int64'], return: 'double' },
      (p, n) => evaluate(new Float64Array(toArrayBuffer(p as bigint, Number(n) * 8))));
    console.log(functions.run(pointer) === 105 ? 'ok C code got 105' : 'wrong value');
  },
  async reload() {
    const file = join(arg, 'reload.' + ext);
    const write = (value: number) => writeFileSync(file, ext === 'cts'
      ? `function evaluate(closes: Float64Array): number { return ${value}; }\nexports.evaluate = evaluate;\n`
      : `export function evaluate(closes: Float64Array): number { return ${value}; }\n`);
    let version = 0;
    const load = async () => {
      if (ext === 'mts') return import(`${pathToFileURL(file)}?v=${++version}`);
      const require = createRequire(import.meta.url), plugin = require(file);
      delete require.cache[file];
      return plugin;
    };
    const reload = async (n: number) => { for (let i = 0; i < n; i++) (await load()).evaluate(closes); };
    const heap = async () => { for (let i = 0; i < 5; i++) { gc!({ type: 'major', execution: 'sync', flavor: 'last-resort' }); await turn(); } return process.memoryUsage().heapUsed; };
    write(1); await reload(1000); // the first round also pays for what the loader and the JIT set up once
    const before = await heap(); await reload(1000); const grown = (await heap()) - before;
    write(2); const fresh = (await load()).evaluate(closes) === 2; // a cache hit would also cost nothing
    console.log(`${fresh && grown < 100_000 ? 'ok ' : ''}${(grown / 1024).toFixed(0)} KB, a changed file ${fresh ? 'gives the new code' : 'still gives the old code'}`);
  },
  async worker() {
    const good = await inWorker(plugin('alpha_v1'), 'evaluate(workerData.closes)');
    const fail = await inWorker(plugin('fail'), 'evaluate(workerData.closes)'), fault = await inWorker(plugin('fault'), 'evaluate(workerData.closes)');
    console.log(`${good === '105' ? 'ok ' : ''}alpha ${good}; fail: ${fail}; fault: ${fault}; the host is still here`);
  },
};
await tests[test]();
