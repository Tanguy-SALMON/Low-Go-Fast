package indicator

import (
	"math"
	"testing"
)

// ramp returns n values start, start+step, start+2*step, ...
func ramp(n int, start, step float64) []float64 {
	out := make([]float64, n)
	for i := range out {
		out[i] = start + float64(float64(i)*step)
	}
	return out
}

func checkFrom(t *testing.T, got, want []float64, first int) {
	t.Helper()
	for i := first; i < len(want); i++ {
		if math.Abs(got[i]-want[i]) > 1e-12 {
			t.Errorf("index %d: got %v, want %v", i, got[i], want[i])
		}
	}
}

func TestEMA(t *testing.T) {
	got := make([]float64, 5)
	EMA(got, []float64{1, 2, 3, 8, 6}, 3) // alpha = 0.5
	checkFrom(t, got, []float64{0, 0, 2, 5, 5.5}, 2)
}

// TestEMANotFused uses operands whose fused and separately rounded results differ.
func TestEMANotFused(t *testing.T) {
	differs := false
	for i := 1; i < 200; i++ {
		c0, c1 := 0.1*float64(i), 0.3*float64(i)+0.07
		seed := (0 + c0 + c0) / 2
		alpha, d := 2.0/3.0, c1-seed
		product := float64(alpha * d)
		want := seed + product
		differs = differs || want != math.FMA(alpha, d, seed)
		got := make([]float64, 3)
		EMA(got, []float64{c0, c0, c1}, 2)
		if got[2] != want {
			t.Fatalf("i=%d: got %x, want %x", i, got[2], want)
		}
	}
	if !differs {
		t.Error("no operand tells a fused operation apart")
	}
}

func TestATR(t *testing.T) {
	const n = ATRPeriod + 2
	highs, lows, closes := ramp(n, 12, 0), ramp(n, 10, 0), ramp(n, 11, 0)
	highs[n-1] = 26 // true range 26 - 10 = 16
	got := make([]float64, n)
	ATR(got, highs, lows, closes)
	if got[ATRPeriod] != 2 || got[n-1] != 3 { // (2*13 + 16) / 14 = 3
		t.Errorf("got %v and %v, want 2 and 3", got[ATRPeriod], got[n-1])
	}
}

func TestTrueRange(t *testing.T) {
	for _, tt := range []struct{ high, low, prev, want float64 }{
		{12, 10, 11, 2}, {12, 10, 5, 7}, {12, 10, 20, 10},
	} {
		if got := trueRange(tt.high, tt.low, tt.prev); got != tt.want {
			t.Errorf("trueRange(%v, %v, %v) = %v, want %v", tt.high, tt.low, tt.prev, got, tt.want)
		}
	}
}

func TestRSI(t *testing.T) {
	got := make([]float64, 4)
	RSI(got, []float64{10, 13, 12, 12}, 2) // gains 3,0,0 losses 0,1,0
	checkFrom(t, got, []float64{0, 0, 75, 75}, 2)

	RSI(got, ramp(4, 5, 0), 2)
	checkFrom(t, got, []float64{0, 0, 50, 50}, 2)

	RSI(got, ramp(4, 5, 1), 2)
	checkFrom(t, got, []float64{0, 0, 100, 100}, 2)
}

func TestSlope(t *testing.T) {
	closes := ramp(6, 10, 2)
	weights := make([]float64, 4)
	SlopeWeights(weights)
	checkFrom(t, weights, []float64{-1.5, -0.5, 0.5, 1.5}, 0)
	got := make([]float64, len(closes))
	Slope(got, closes, weights)
	for i := 3; i < len(closes); i++ {
		if want := 2 / closes[i] * 10000; math.Abs(got[i]-want) > 1e-9 {
			t.Errorf("index %d: got %v, want %v", i, got[i], want)
		}
	}
}

func TestChannelExcludesCurrentBar(t *testing.T) {
	hh, ll := make([]float64, 5), make([]float64, 5)
	Channel(hh, ll, []float64{3, 5, 4, 9, 1}, []float64{2, 1, 3, 0, 1}, 2)
	checkFrom(t, hh, []float64{0, 0, 5, 5, 9}, 2)
	checkFrom(t, ll, []float64{0, 0, 1, 1, 0}, 2)
}

func TestShortSeriesIsLeftUntouched(t *testing.T) {
	dst, in := []float64{-1, -1, -1}, []float64{1, 2, 3}
	weights := make([]float64, 5)
	EMA(dst, in, 5)
	ATR(dst, in, in, in)
	RSI(dst, in, 5)
	Slope(dst, in, weights)
	Channel(dst, dst, in, in, 5)
	checkFrom(t, dst, []float64{-1, -1, -1}, 0)
}
