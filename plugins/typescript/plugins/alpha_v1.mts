export function evaluate(closes: Float64Array): number {
  let sum = 0;
  for (const close of closes) sum += close;
  return sum / closes.length;
}
