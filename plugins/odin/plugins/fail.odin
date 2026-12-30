package plugin

// index out of bounds: the slice knows its length, a bare [^]f64 does not
@(export)
evaluate :: proc "c" (closes: [^]f64, count: i64) -> f64 { return closes[:count][count] }
