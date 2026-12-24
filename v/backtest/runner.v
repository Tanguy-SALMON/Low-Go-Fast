module backtest

import sync.stdatomic

// Unit is one backtest to run: a setting on a symbol, both by index.
pub struct Unit {
pub:
	sid    int
	symbol int
}

// Job is what the workers share: read-only inputs, the next unit to take and the result slots.
struct Job {
	series   []Series
	settings []Setting
	units    []Unit
mut:
	next    &stdatomic.AtomicVal[int]
	results []UnitResult // results[i] is written only by the worker that took units[i]
}

// select_units lists the units to run, in output order: the settings with sid % step == 0,
// and for each of them every symbol.
pub fn select_units(setting_count int, symbol_count int, step int) []Unit {
	mut units := []Unit{}
	for sid in 0 .. setting_count {
		if sid % step != 0 {
			continue
		}
		for symbol in 0 .. symbol_count {
			units << Unit{sid, symbol}
		}
	}
	return units
}

// run_units computes every unit and returns the results in the order of `units`. With one
// thread everything runs on the calling thread; otherwise `threads` workers share the units.
pub fn run_units(series []Series, settings []Setting, units []Unit, threads int) []UnitResult {
	mut job := &Job{
		series:   series
		settings: settings
		units:    units
		next:     stdatomic.new_atomic(0)
		results:  []UnitResult{len: units.len}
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

// work takes units one by one until none is left, reusing one workspace.
fn (mut job Job) work() {
	mut max_bars := 0
	for s in job.series {
		if s.len() > max_bars {
			max_bars = s.len()
		}
	}
	mut workspace := new_workspace(max_bars)
	for {
		i := job.next.add(1) // returns the value before the addition
		if i >= job.units.len {
			return
		}
		unit := job.units[i]
		job.results[i] = workspace.run_unit(&job.series[unit.symbol], &job.settings[unit.sid])
	}
}
