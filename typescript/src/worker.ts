/** Worker thread entry: drains the shared queue passed in workerData. */
import { workerData } from "node:worker_threads";
import { drainQueue, type Setting, type WorkQueue } from "./backtest.js";
import type { Candles } from "./candles.js";

const data = workerData as { candles: Candles[]; grid: Setting[]; queue: WorkQueue };
drainQueue(data.candles, data.grid, data.queue);
