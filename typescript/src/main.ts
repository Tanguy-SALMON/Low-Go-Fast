/** CLI entry: `node main.js <data_dir> <out_file> <threads> [step]` (SPEC sections 1, 7, 8, 9). */
import { writeFileSync } from "node:fs";
import { basename, dirname } from "node:path";
import { performance } from "node:perf_hooks";
import { fileURLToPath } from "node:url";
import { Worker } from "node:worker_threads";
import { buildGrid, drainQueue, makeQueue, type Setting, type WorkQueue } from "./backtest.js";
import { CandleError, loadCandles, type Candles } from "./candles.js";
import { f64Hex, formatFixed6, Fnv64, hashHex } from "./format.js";

const USAGE = "usage: node main.js <data_dir> <out_file> <threads> [step]";
const HEADER =
  "sid,symbol,fast,slow,slope_len,slope_min_c,brk,rsi_n,rsi_hi,kstop_t,ktgt_t,hold,trades,wins,net_bps,net_bits,hash\n";

/** Parsed command line. */
interface Args {
  dataDir: string;
  outFile: string;
  threads: number;
  step: number;
}

/** Parses a positive decimal integer, or returns null. */
function parsePositive(s: string): number | null {
  if (!/^[0-9]+$/.test(s)) return null;
  const v = Number(s);
  return Number.isSafeInteger(v) && v >= 1 ? v : null;
}

/** Parses argv (after `node main.js`), or returns null on any usage error. */
function parseArgs(argv: string[]): Args | null {
  if (argv.length !== 3 && argv.length !== 4) return null;
  const threads = parsePositive(argv[2]!);
  const step = argv.length === 4 ? parsePositive(argv[3]!) : 1;
  if (threads === null || step === null) return null;
  return { dataDir: argv[0]!, outFile: argv[1]!, threads, step };
}

/** Build label = name of the output directory holding this script (dist/none or dist/light). */
function buildLabel(): string {
  return basename(dirname(fileURLToPath(import.meta.url)));
}

/** Runs the queue on `threads` workers (or inline for 1) and resolves when every unit is done. */
async function compute(candles: Candles[], grid: Setting[], queue: WorkQueue, threads: number): Promise<void> {
  if (threads === 1) {
    drainQueue(candles, grid, queue);
    return;
  }
  const url = new URL("./worker.js", import.meta.url);
  const jobs = Array.from({ length: threads }, () => {
    const w = new Worker(url, { workerData: { candles, grid, queue } });
    return new Promise<void>((resolve, reject) => {
      w.once("error", reject);
      w.once("exit", (code) => (code === 0 ? resolve() : reject(new Error(`worker exited with code ${code}`))));
    });
  });
  await Promise.all(jobs);
}

/** Program body; returns the process exit code. */
async function main(): Promise<number> {
  const args = parseArgs(process.argv.slice(2));
  if (args === null) {
    process.stderr.write(USAGE + "\n");
    return 2;
  }
  const grid = buildGrid();

  const t0 = performance.now();
  const candles = loadCandles(args.dataDir);
  const t1 = performance.now();

  const nsym = candles.length;
  const units: number[] = [];
  for (const s of grid) if (s.sid % args.step === 0) for (let k = 0; k < nsym; k++) units.push(s.sid * nsym + k);
  const queue = makeQueue(units);

  const t2 = performance.now();
  await compute(candles, grid, queue, args.threads);
  const t3 = performance.now();

  let trades = 0;
  let wins = 0;
  let total = 0.0;
  const totalHash = new Fnv64();
  const lines: string[] = [HEADER];
  for (let slot = 0; slot < units.length; slot++) {
    const u = units[slot]!;
    const s = grid[Math.floor(u / nsym)]!;
    const tr = queue.resF64[slot * 3]!;
    const wn = queue.resF64[slot * 3 + 1]!;
    const net = queue.resF64[slot * 3 + 2]!;
    const hi = queue.resU32[slot * 2]!;
    const lo = queue.resU32[slot * 2 + 1]!;
    trades += tr;
    wins += wn;
    total = total + net;
    totalHash.hash(hi, lo);
    lines.push(
      `${s.sid},${candles[u % nsym]!.symbol},${s.fast},${s.slow},${s.slopeLen},${s.slopeMinC},${s.brk},` +
        `${s.rsiN},${s.rsiHi},${s.kstopT},${s.ktgtT},${s.hold},${tr},${wn},` +
        `${formatFixed6(net)},${f64Hex(net)},${hashHex(hi, lo)}\n`,
    );
  }
  writeFileSync(args.outFile, lines.join(""));
  const t4 = performance.now();

  const bars = candles.reduce((acc, c) => acc + c.close.length, 0);
  const sec = (ms: number) => (ms / 1000).toFixed(3);
  process.stdout.write(
    `lang=typescript build=${buildLabel()} threads=${args.threads}\n` +
      `symbols=${nsym} bars=${bars} settings=${grid.length} units=${units.length}\n` +
      `trades=${trades} wins=${wins} net_bps=${formatFixed6(total)} net_bits=${f64Hex(total)} ` +
      `hash=${hashHex(totalHash.hi, totalHash.lo)}\n` +
      `load_s=${sec(t1 - t0)} compute_s=${sec(t3 - t2)} write_s=${sec(t4 - t3)}\n`,
  );
  return 0;
}

try {
  process.exitCode = await main();
} catch (err) {
  if (err instanceof CandleError || (err instanceof Error && "code" in err)) {
    process.stderr.write(`error: ${err.message}\n`);
    process.exitCode = 1;
  } else {
    throw err;
  }
}
