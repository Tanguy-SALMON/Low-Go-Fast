module plugin

@[export: 'evaluate']
pub fn evaluate(closes &f64, _count i64) f64 {
	return unsafe { closes[0] }
}
