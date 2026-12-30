export function evaluate(closes: Float64Array): number { return closes[closes.length - 1] - closes[0]; }
