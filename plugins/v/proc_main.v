// stand-alone form of a plugin: one line of closes in, one value out
module main

import os
import plugin

fn main() {
	unbuffer_stdout()
	for {
		line := os.get_raw_line()
		if line == '' {
			break
		}
		closes := line.fields().map(it.f64())
		println(plugin.evaluate(closes.data, closes.len))
	}
}
