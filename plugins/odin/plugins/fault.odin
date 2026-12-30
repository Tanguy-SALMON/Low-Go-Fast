package plugin

import "base:intrinsics"

@(export)
evaluate :: proc "c" (closes: [^]f64, count: i64) -> f64 {
	intrinsics.volatile_store((^f64)(uintptr(0)), closes[count - 1])
	return 0
}
