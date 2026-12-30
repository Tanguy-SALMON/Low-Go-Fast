package plugin

@(export)
evaluate :: proc "c" (closes: [^]f64, count: i64) -> f64 { return closes[count - 1] - closes[0] }
