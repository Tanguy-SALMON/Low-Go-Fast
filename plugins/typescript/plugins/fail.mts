// reading past the end gives undefined, not an error: the ordinary error of the language is a throw
export function evaluate(closes: Float64Array): number { throw new RangeError(`no close at index ${closes.length}`); }
