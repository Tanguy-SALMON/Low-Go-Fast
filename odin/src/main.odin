package langbench

import "core:fmt"
import "core:os"
import "core:time"

// Set by the build command: -define:BUILD=light (SPEC 8.2 line 1).
BUILD :: #config(BUILD, "none")

usage :: proc() -> ! {
	fmt.eprintln("usage: langbench <data_dir> <out_file> <threads> [step]")
	os.exit(2)
}

parse_positive :: proc(s: string) -> int {
	if len(s) == 0 || len(s) > 9 {usage()}
	v := 0
	for ch in transmute([]u8)s {
		if ch < '0' || ch > '9' {usage()}
		v = v * 10 + int(ch - '0')
	}
	if v < 1 {usage()}
	return v
}

main :: proc() {
	args := os.args
	if len(args) != 4 && len(args) != 5 {usage()}
	threads := parse_positive(args[3])
	step := len(args) == 5 ? parse_positive(args[4]) : 1

	t0 := time.tick_now()
	series, err := load_candles(args[1])
	if err != "" {
		fmt.eprintln("error:", err)
		os.exit(1)
	}
	load_s := time.duration_seconds(time.tick_since(t0))

	grid := make_grid()
	units := make_units(grid, len(series), step)

	t1 := time.tick_now()
	results := run_units(series, units, threads)
	compute_s := time.duration_seconds(time.tick_since(t1))

	t2 := time.tick_now()
	text := format_results(series, units, results)
	if werr := os.write_entire_file(args[2], text); werr != nil {
		fmt.eprintln("error: cannot write", args[2])
		os.exit(1)
	}
	write_s := time.duration_seconds(time.tick_since(t2))

	bars := 0
	for s in series {bars += len(s.c)}
	tot := totals(results)
	fmt.printfln("lang=odin build=%s threads=%d", BUILD, threads)
	fmt.printfln("symbols=%d bars=%d settings=%d units=%d", len(series), bars, GRID_SIZE, len(units))
	fmt.printfln("trades=%d wins=%d net_bps=%s net_bits=%016x hash=%016x", tot.trades, tot.wins, fixed6(tot.net), transmute(u64)tot.net, tot.hash)
	fmt.printfln("load_s=%.3f compute_s=%.3f write_s=%.3f", load_s, compute_s, write_s)
}
