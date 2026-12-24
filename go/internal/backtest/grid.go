package backtest

// GridSize is the number of settings of the full grid.
const GridSize = 2304

// Setting is one combination of the strategy parameters (SPEC section 6).
type Setting struct {
	ID          int // position in the full grid
	Fast        int // EMA fast period
	Slow        int // EMA slow period
	SlopeLen    int // regression window, bars
	SlopeMinC   int // minimum slope, hundredths of a bps per bar
	Breakout    int // breakout lookback, bars
	RSIPeriod   int // RSI period
	RSIHigh     int // RSI ceiling for longs; the floor for shorts is 100 - RSIHigh
	StopTenth   int // stop distance, tenths of ATR
	TargetTenth int // target distance, tenths of ATR
	Hold        int // time exit, bars held
}

// axis is one dimension of the grid: its values and the field they set.
type axis struct {
	values []int
	field  func(*Setting) *int
}

// axes lists the grid dimensions, slowest-varying first.
var axes = []axis{
	{[]int{5, 10, 20}, func(s *Setting) *int { return &s.Fast }},
	{[]int{50, 100, 200}, func(s *Setting) *int { return &s.Slow }},
	{[]int{20, 40}, func(s *Setting) *int { return &s.SlopeLen }},
	{[]int{10, 40}, func(s *Setting) *int { return &s.SlopeMinC }},
	{[]int{20, 40}, func(s *Setting) *int { return &s.Breakout }},
	{[]int{9, 14}, func(s *Setting) *int { return &s.RSIPeriod }},
	{[]int{70, 80}, func(s *Setting) *int { return &s.RSIHigh }},
	{[]int{15, 25}, func(s *Setting) *int { return &s.StopTenth }},
	{[]int{20, 40}, func(s *Setting) *int { return &s.TargetTenth }},
	{[]int{60, 240}, func(s *Setting) *int { return &s.Hold }},
}

// Grid returns, in grid order, the settings whose ID is a multiple of step.
func Grid(step int) []Setting {
	settings := make([]Setting, 0, (GridSize-1)/step+1)
	for id := 0; id < GridSize; id += step {
		settings = append(settings, settingAt(id))
	}
	return settings
}

// settingAt decodes a grid position: the last axis varies fastest.
func settingAt(id int) Setting {
	s := Setting{ID: id}
	rest := id
	for i := len(axes) - 1; i >= 0; i-- {
		n := len(axes[i].values)
		*axes[i].field(&s) = axes[i].values[rest%n]
		rest /= n
	}
	return s
}

// warmup returns the first bar at which every indicator of the setting is valid.
func (s *Setting) warmup() int {
	return max(s.Slow-1, s.Fast-1, atrFirst, s.RSIPeriod, s.SlopeLen-1, s.Breakout)
}
