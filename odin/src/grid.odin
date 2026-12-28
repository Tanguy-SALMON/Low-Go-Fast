package langbench

Setting :: struct {
	sid, fast, slow, slope_len, slope_min_c, brk, rsi_n, rsi_hi, kstop_t, ktgt_t, hold: int,
}

GRID_SIZE :: 2304

// SPEC 6: nested loops, first field outermost; sid in generation order.
make_grid :: proc() -> []Setting {
	g := make([]Setting, GRID_SIZE)
	sid := 0
	for fast in ([]int{5, 10, 20}) {
	for slow in ([]int{50, 100, 200}) {
	for slope_len in ([]int{20, 40}) {
	for slope_min_c in ([]int{10, 40}) {
	for brk in ([]int{20, 40}) {
	for rsi_n in ([]int{9, 14}) {
	for rsi_hi in ([]int{70, 80}) {
	for kstop_t in ([]int{15, 25}) {
	for ktgt_t in ([]int{20, 40}) {
	for hold in ([]int{60, 240}) {
		g[sid] = {sid, fast, slow, slope_len, slope_min_c, brk, rsi_n, rsi_hi, kstop_t, ktgt_t, hold}
		sid += 1
	}}}}}}}}}}
	return g
}
