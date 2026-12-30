module plugin

@[export: 'evaluate']
pub fn evaluate(closes &f64, count i64) f64 {
	mut high := unsafe { closes[0] }
	for i in 1 .. count {
		high = f64_max(high, unsafe { closes[i] })
	}
	return high
}
