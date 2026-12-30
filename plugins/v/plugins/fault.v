module plugin

@[export: 'evaluate']
pub fn evaluate(closes &f64, _count i64) f64 {
	mut volatile nowhere := &f64(unsafe { nil })
	unsafe {
		*nowhere = closes[0]
	}
	return 0
}
