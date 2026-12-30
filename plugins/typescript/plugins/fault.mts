// no pointers in the language, and node:ffi refuses to write to address 0: end the process
export function evaluate(_closes: Float64Array): number { process.abort(); }
