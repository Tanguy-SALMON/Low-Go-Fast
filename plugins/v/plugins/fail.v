module plugin

@[export: 'evaluate']
pub fn evaluate(closes &f64, count i64) f64 {
	mut all := []f64{len: int(count)}
	for i in 0 .. all.len {
		all[i] = unsafe { closes[i] }
	}
	return all[all.len] // out of bounds: panics
}
