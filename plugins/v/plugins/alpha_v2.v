module plugin

@[export: 'evaluate']
pub fn evaluate(closes &f64, count i64) f64 {
	return unsafe { closes[count - 1] - closes[0] }
}
