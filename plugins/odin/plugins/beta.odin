package plugin

@(export)
evaluate :: proc "c" (closes: [^]f64, count: i64) -> f64 {
	high := closes[0]
	for c in closes[1:count] { high = max(high, c) }
	return high
}
