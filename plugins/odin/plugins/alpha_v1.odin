package plugin

@(export)
evaluate :: proc "c" (closes: [^]f64, count: i64) -> f64 {
	sum: f64
	for c in closes[:count] { sum += c }
	return sum / f64(count)
}
