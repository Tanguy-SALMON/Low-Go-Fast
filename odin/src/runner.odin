package langbench

import "core:sync"
import "core:thread"

Unit :: struct {
	setting: Setting,
	k:       int, // symbol index
}

// Run units in increasing u: settings with sid % step == 0, every symbol of each.
make_units :: proc(grid: []Setting, nsym, step: int) -> []Unit {
	units: [dynamic]Unit
	for st in grid {
		if st.sid % step != 0 {continue}
		for k in 0 ..< nsym {append(&units, Unit{st, k})}
	}
	return units[:]
}

Job :: struct {
	series:  []Series,
	units:   []Unit,
	results: []Result,
	next:    int, // next unit to hand out, atomic
	max_len: int,
}

worker :: proc(job: ^Job) {
	sc := scratch_make(job.max_len)
	for {
		i := sync.atomic_add(&job.next, 1)
		if i >= len(job.units) {break}
		u := job.units[i]
		job.results[i] = run_unit(&job.series[u.k], u.setting, &sc)
	}
}

// One result slot per unit; units are handed out one at a time to the workers.
run_units :: proc(series: []Series, units: []Unit, threads: int) -> []Result {
	job := Job{series = series, units = units, results = make([]Result, len(units))}
	for s in series {job.max_len = max(job.max_len, len(s.c))}
	if threads == 1 {
		worker(&job)
		return job.results
	}
	ts := make([]^thread.Thread, threads)
	for i in 0 ..< threads {
		ts[i] = thread.create_and_start_with_poly_data(&job, worker)
	}
	for t in ts {
		thread.join(t)
		thread.destroy(t)
	}
	return job.results
}
