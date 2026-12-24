module main

import sync.stdatomic

// Job is the work shared by the workers. `symbols` and `settings` are only read; each unit
// writes its own slot of `results`; `next` hands out the units one by one.
@[heap]
struct Job {
	symbols  []Candles
	settings []Setting
mut:
	next    &stdatomic.AtomicVal[int]
	results []UnitResult
}

// run_units computes every setting on every symbol. The result of unit i (setting i / symbols,
// symbol i % symbols) is at index i whatever the number of threads.
fn run_units(symbols []Candles, settings []Setting, threads int) []UnitResult {
	mut job := &Job{
		symbols:  symbols
		settings: settings
		next:     stdatomic.new_atomic(0)
		results:  []UnitResult{len: symbols.len * settings.len}
	}
	if threads == 1 {
		job.work()
		return job.results
	}
	mut workers := []thread{cap: threads}
	for _ in 0 .. threads {
		workers << spawn job.work()
	}
	workers.wait()
	return job.results
}

// work takes units until none is left. The indicator arrays are allocated once per worker.
fn (mut job Job) work() {
	mut longest := 0
	for symbol in job.symbols {
		longest = int_max(longest, symbol.closes.len)
	}
	mut ind := new_indicators(longest)
	for {
		unit := job.next.add(1) // the value before the addition
		if unit >= job.results.len {
			return
		}
		setting := &job.settings[unit / job.symbols.len]
		candles := &job.symbols[unit % job.symbols.len]
		job.results[unit] = run_unit(candles, setting, mut ind)
	}
}

// run_unit computes all the indicators of one unit from the candles, then simulates it.
fn run_unit(candles &Candles, setting &Setting, mut ind Indicators) UnitResult {
	ind.compute(candles, setting)
	return simulate(candles, ind, new_rules(setting))
}
