// stand-alone form of a plugin: one line of closes in, one value out
import { createInterface } from 'node:readline';
import { pathToFileURL } from 'node:url';
const { evaluate } = await import(pathToFileURL(process.argv[2]).href);
for await (const line of createInterface({ input: process.stdin }))
  console.log(String(evaluate(Float64Array.from(line.trim().split(' '), Number))));
