module plugin

@[export: 'evaluate']
pub fn evaluate(closes &f64, count i64) f64 {
	mut sum := 0.0
	for i in 0 .. count {
		sum += unsafe { closes[i] }
	}
	return sum / f64(count)
}
