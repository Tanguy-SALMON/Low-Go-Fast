// Package backtest runs the strategy over the settings grid (SPEC sections 5 to 7).
package backtest

import (
	"langbench/internal/indicator"
	"langbench/internal/market"
)

const (
	atrFirst = indicator.ATRPeriod // first valid index of the ATR
	costBps  = 10.0                // round trip: (3 bps fee + 2 bps slippage) x 2 sides
)

// side is the direction of a position.
type side int

const (
	flat  side = 0
	long  side = 1
	short side = -1
)

// Result is the outcome of one unit: one setting on one symbol.
type Result struct {
	Trades int
	Wins   int
	NetBps float64
	Hash   Hash
}

// position is the open trade, if any (side flat otherwise).
type position struct {
	side     side
	entryBar int
	entry    float64
	stop     float64
	target   float64
}

// thresholds holds the setting's parameters converted to float64.
type thresholds struct {
	slopeMin  float64 // bps per bar
	rsiHigh   float64
	rsiLow    float64
	stopATR   float64 // stop distance in ATRs
	targetATR float64 // target distance in ATRs
}

// newThresholds converts the integer parameters of a setting.
func newThresholds(s *Setting) thresholds {
	return thresholds{
		slopeMin:  float64(s.SlopeMinC) / 100,
		rsiHigh:   float64(s.RSIHigh),
		rsiLow:    float64(100 - s.RSIHigh),
		stopATR:   float64(s.StopTenth) / 10,
		targetATR: float64(s.TargetTenth) / 10,
	}
}

// workspace holds one worker's scratch arrays. They are reused between units for
// their memory only: every unit recomputes all of them.
type workspace struct {
	emaFast, emaSlow []float64
	atr, rsi, slope  []float64
	hh, ll           []float64
	weights          []float64
}

// newWorkspace allocates scratch arrays for series of up to bars candles.
func newWorkspace(bars int) *workspace {
	column := func() []float64 { return make([]float64, bars) }
	return &workspace{
		emaFast: column(), emaSlow: column(),
		atr: column(), rsi: column(), slope: column(),
		hh: column(), ll: column(),
	}
}

// runUnit computes the indicators of one setting on one symbol, then simulates it.
func (w *workspace) runUnit(c *market.Series, s *Setting) Result {
	w.compute(c, s)
	return w.simulate(c, s)
}

// compute fills the workspace with every indicator of the setting.
func (w *workspace) compute(c *market.Series, s *Setting) {
	n := c.Len()
	if cap(w.weights) < s.SlopeLen {
		w.weights = make([]float64, s.SlopeLen)
	}
	w.weights = w.weights[:s.SlopeLen]

	indicator.EMA(w.emaFast[:n], c.Close, s.Fast)
	indicator.EMA(w.emaSlow[:n], c.Close, s.Slow)
	indicator.ATR(w.atr[:n], c.High, c.Low, c.Close)
	indicator.RSI(w.rsi[:n], c.Close, s.RSIPeriod)
	indicator.SlopeWeights(w.weights)
	indicator.Slope(w.slope[:n], c.Close, w.weights)
	indicator.Channel(w.hh[:n], w.ll[:n], c.High, c.Low, s.Breakout)
}

// simulate walks the bars once. On each bar it first manages the open position,
// then, if flat, looks for a signal on the close, filled at the next bar's open.
func (w *workspace) simulate(c *market.Series, s *Setting) Result {
	var (
		res  = Result{Hash: fnvOffset}
		th   = newThresholds(s)
		warm = s.warmup()
		last = c.Len() - 1
		pos  position
	)
	for t := range c.Len() {
		if pos.side != flat {
			timeUp := t-pos.entryBar+1 >= s.Hold || t == last
			if price, exits := pos.exitPrice(c, t, timeUp); exits {
				res.book(&pos, t, price)
				pos.side = flat
			}
		}
		if pos.side == flat && t >= warm && t < last && w.atr[t] > 0 {
			if signal := w.signal(c.Close[t], t, &th); signal != flat {
				pos = open(signal, t+1, c.Open[t+1], w.atr[t], &th)
			}
		}
	}
	return res
}

// signal returns the direction to enter after the close of bar t, or flat. It
// reads bars up to t only.
func (w *workspace) signal(closePrice float64, t int, th *thresholds) side {
	fast, slow, slope, rsi := w.emaFast[t], w.emaSlow[t], w.slope[t], w.rsi[t]
	switch {
	case fast > slow && slope > th.slopeMin && rsi < th.rsiHigh && closePrice > w.hh[t]:
		return long
	case fast < slow && slope < -th.slopeMin && rsi > th.rsiLow && closePrice < w.ll[t]:
		return short
	default:
		return flat
	}
}

// open returns a position filled at price on bar, with its stop and target set
// from the ATR of the signal bar. The float64 conversions forbid fused operations.
func open(dir side, bar int, price, atr float64, th *thresholds) position {
	stopDist := float64(th.stopATR * atr)
	targetDist := float64(th.targetATR * atr)
	if dir == long {
		return position{long, bar, price, price - stopDist, price + targetDist}
	}
	return position{short, bar, price, price + stopDist, price - targetDist}
}

// exitPrice reports whether the position exits on bar t, and at what price. The
// stop is checked before the target, so a bar touching both exits at the stop; a
// gap through a level exits at the open; timeUp exits at the close.
func (p *position) exitPrice(c *market.Series, t int, timeUp bool) (price float64, exits bool) {
	o, h, l := c.Open[t], c.High[t], c.Low[t]
	if p.side == long {
		switch {
		case o <= p.stop:
			return o, true
		case l <= p.stop:
			return p.stop, true
		case o >= p.target:
			return o, true
		case h >= p.target:
			return p.target, true
		}
	} else {
		switch {
		case o >= p.stop:
			return o, true
		case h >= p.stop:
			return p.stop, true
		case o <= p.target:
			return o, true
		case l <= p.target:
			return p.target, true
		}
	}
	return c.Close[t], timeUp
}

// book adds the trade closed on exitBar at price to the result, net of costs.
func (r *Result) book(p *position, exitBar int, price float64) {
	diff, sideByte := price-p.entry, byte(1)
	if p.side == short {
		diff, sideByte = p.entry-price, 2
	}
	gross := float64(diff / p.entry * 10000)
	net := gross - costBps
	r.Trades++
	if net > 0 {
		r.Wins++
	}
	r.NetBps += net
	r.Hash = r.Hash.addUint64(uint64(p.entryBar)).addUint64(uint64(exitBar)).addByte(sideByte)
}
