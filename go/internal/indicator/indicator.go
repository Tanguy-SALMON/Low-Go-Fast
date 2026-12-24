// Package indicator computes the indicators of SPEC section 4.
//
// Every function fills dst, which has the length of its inputs, from its first
// valid index on. Entries before that index are left untouched and must not be
// read. When the series is too short for a first value, dst is left untouched.
//
// Go may fuse x*y + z into one operation, even across statements. An explicit
// float64 conversion of the product forbids it (Go specification, "Floating-point
// operators"), so every product that feeds a sum here is written float64(x*y).
package indicator

import "math"

// ATRPeriod is the fixed period of the average true range.
const ATRPeriod = 14

// EMA fills dst with the exponential moving average of closes over n bars,
// seeded with their simple mean. First valid index: n-1.
func EMA(dst, closes []float64, n int) {
	if len(closes) < n {
		return
	}
	sum := 0.0
	for _, c := range closes[:n] {
		sum += c
	}
	prev := sum / float64(n)
	dst[n-1] = prev
	alpha := 2.0 / float64(n+1)
	for i := n; i < len(closes); i++ {
		d := closes[i] - prev
		prev += float64(alpha * d)
		dst[i] = prev
	}
}

// ATR fills dst with Wilder's average true range over ATRPeriod bars.
// First valid index: ATRPeriod.
func ATR(dst, highs, lows, closes []float64) {
	if len(closes) <= ATRPeriod {
		return
	}
	sum := 0.0
	for i := 1; i <= ATRPeriod; i++ {
		sum += trueRange(highs[i], lows[i], closes[i-1])
	}
	prev := sum / ATRPeriod
	dst[ATRPeriod] = prev
	for i := ATRPeriod + 1; i < len(closes); i++ {
		p := float64(prev * (ATRPeriod - 1))
		q := p + trueRange(highs[i], lows[i], closes[i-1])
		prev = q / ATRPeriod
		dst[i] = prev
	}
}

// trueRange returns the largest of the bar's range and its distances to the
// previous close.
func trueRange(high, low, prevClose float64) float64 {
	largest := high - low
	if a := math.Abs(high - prevClose); a > largest {
		largest = a
	}
	if b := math.Abs(low - prevClose); b > largest {
		largest = b
	}
	return largest
}

// RSI fills dst with Wilder's relative strength index of closes over n bars.
// First valid index: n.
func RSI(dst, closes []float64, n int) {
	if len(closes) <= n {
		return
	}
	sumGain, sumLoss := 0.0, 0.0
	for i := 1; i <= n; i++ {
		gain, loss := change(closes[i-1], closes[i])
		sumGain += gain
		sumLoss += loss
	}
	period, keep := float64(n), float64(n-1)
	avgGain, avgLoss := sumGain/period, sumLoss/period
	dst[n] = strength(avgGain, avgLoss)
	for i := n + 1; i < len(closes); i++ {
		gain, loss := change(closes[i-1], closes[i])
		avgGain = (float64(avgGain*keep) + gain) / period
		avgLoss = (float64(avgLoss*keep) + loss) / period
		dst[i] = strength(avgGain, avgLoss)
	}
}

// change splits the move between two closes into a gain and a loss, both >= 0.
func change(prev, cur float64) (gain, loss float64) {
	d := cur - prev
	if d > 0 {
		return d, 0
	}
	if d < 0 {
		return 0, -d
	}
	return 0, 0
}

// strength maps the average gain and loss to an RSI between 0 and 100.
func strength(avgGain, avgLoss float64) float64 {
	if avgLoss == 0 {
		if avgGain == 0 {
			return 50
		}
		return 100
	}
	rs := avgGain / avgLoss
	return 100 - 100/(1+rs)
}

// SlopeWeights fills dst with the centred bar positions of a regression window
// of len(dst) bars: j - (len-1)/2.
func SlopeWeights(dst []float64) {
	// The compiler turns "/ 2" into "* 0.5": the conversion keeps it from being fused.
	half := float64(float64(len(dst)-1) / 2)
	for j := range dst {
		dst[j] = float64(j) - half
	}
}

// Slope fills dst with the least-squares slope of the last len(weights) closes,
// in basis points of the close per bar. It is computed directly, O(len) per bar.
// First valid index: len(weights)-1.
func Slope(dst, closes, weights []float64) {
	n := len(weights)
	sxx := float64(n*(n*n-1)) / 12
	for i := n - 1; i < len(closes); i++ {
		window := closes[i-n+1 : i+1]
		window = window[:len(weights)] // lets the compiler drop the bounds check below
		acc := 0.0
		for j, w := range weights {
			acc += float64(w * window[j])
		}
		s := acc / sxx
		a := s / closes[i]
		dst[i] = a * 10000
	}
}

// Channel fills hh and ll with the highest high and the lowest low of the n bars
// before each bar, that bar excluded. It is computed directly, O(n) per bar.
// First valid index: n.
func Channel(hh, ll, highs, lows []float64, n int) {
	for i := n; i < len(highs); i++ {
		highWindow := highs[i-n : i]
		lowWindow := lows[i-n : i]
		lowWindow = lowWindow[:len(highWindow)] // drops a bounds check
		top, bottom := highWindow[0], lowWindow[0]
		for j, h := range highWindow {
			if h > top {
				top = h
			}
			if l := lowWindow[j]; l < bottom {
				bottom = l
			}
		}
		hh[i], ll[i] = top, bottom
	}
}
