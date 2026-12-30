// node wasm_call.mjs <file.wasm>: calls evaluate(pointer, count) with the closes of SPEC.md; needs an exported memory
import fs from 'node:fs';
const { instance } = await WebAssembly.instantiate(fs.readFileSync(process.argv[2]), new Proxy({}, { get: () => new Proxy({}, { get: () => () => 0 }) }));
const { memory, evaluate, __heap_base, _initialize } = instance.exports, closes = [100, 102, 101, 105, 107, 106, 110, 109];
_initialize?.();
if (memory.buffer.byteLength < 131072) memory.grow(1);
const at = (__heap_base?.value ?? 65536) + 7 & ~7;
new Float64Array(memory.buffer, at, 8).set(closes);
let v; try { v = evaluate(at, 8n); } catch (e) { if (!(e instanceof TypeError)) throw e; v = evaluate(at, 8); } // 64 or 32 bit count
console.log(v === 105 ? `ok node called the ${fs.statSync(process.argv[2]).size} byte module and got 105` : `wrong value ${v}`);
