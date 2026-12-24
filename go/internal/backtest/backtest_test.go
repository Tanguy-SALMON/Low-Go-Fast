package backtest

import (
	"hash/fnv"
	"math"
	"slices"
	"testing"

	"langbench/internal/market"
)

func TestGrid(t *testing.T) {
	size := 1
	for _, a := range axes {
		size *= len(a.values)
	}
	if size != GridSize {
		t.Fatalf("axes give %d settings, want %d", size, GridSize)
	}
	all := Grid(1)
	if len(all) != GridSize {
		t.Fatalf("len(Grid(1)) = %d", len(all))
	}
	for id, want := range map[int]Setting{
		0:    {0, 5, 50, 20, 10, 20, 9, 70, 15, 20, 60},
		1:    {1, 5, 50, 20, 10, 20, 9, 70, 15, 20, 240},
		256:  {256, 5, 100, 20, 10, 20, 9, 70, 15, 20, 60},
		2303: {2303, 20, 200, 40, 40, 40, 14, 80, 25, 40, 240},
	} {
		if all[id] != want {
			t.Errorf("setting %d = %+v, want %+v", id, all[id], want)
		}
	}
	sampled := Grid(16)
	if len(sampled) != 144 || sampled[143] != all[2288] {
		t.Errorf("Grid(16): %d settings, last %+v", len(sampled), sampled[len(sampled)-1])
	}
	if len(Grid(5000)) != 1 {
		t.Error("a step beyond the grid must keep setting 0")
	}
}

func TestHashMatchesStandardLibrary(t *testing.T) {
	got := fnvOffset.addUint64(0x0102030405060708).addByte(2)
	want := fnv.New64a()
	want.Write([]byte{8, 7, 6, 5, 4, 3, 2, 1, 2}) // never returns an error
	if uint64(got) != want.Sum64() {
		t.Errorf("got %x, want %x", got, want.Sum64())
	}
}

// bar returns a one-candle series.
func bar(o, h, l, c float64) *market.Series {
	return &market.Series{Open: []float64{o}, High: []float64{h}, Low: []float64{l}, Close: []float64{c}}
}

func TestExitPrice(t *testing.T) {
	longPos := position{long, 0, 100, 90, 110}
	shortPos := position{short, 0, 100, 110, 90}
	tests := []struct {
		name   string
		pos    position
		candle *market.Series
		timeUp bool
		price  float64
		exits  bool
	}{
		{"long stop gap", longPos, bar(85, 95, 80, 92), false, 85, true},
		{"long stop before target", longPos, bar(100, 120, 80, 100), false, 90, true},
		{"long target gap", longPos, bar(115, 120, 112, 118), false, 115, true},
		{"long target touch", longPos, bar(100, 110, 95, 105), false, 110, true},
		{"long time", longPos, bar(100, 105, 95, 101), true, 101, true},
		{"long holds", longPos, bar(100, 105, 95, 101), false, 101, false},
		{"short stop gap", shortPos, bar(115, 120, 112, 118), false, 115, true},
		{"short stop before target", shortPos, bar(100, 120, 80, 100), false, 110, true},
		{"short target gap", shortPos, bar(85, 95, 80, 92), false, 85, true},
		{"short target touch", shortPos, bar(100, 105, 90, 95), false, 90, true},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			price, exits := tt.pos.exitPrice(tt.candle, 0, tt.timeUp)
			if price != tt.price || exits != tt.exits {
				t.Errorf("got %v, %v; want %v, %v", price, exits, tt.price, tt.exits)
			}
		})
	}
}

func TestBook(t *testing.T) {
	r := Result{Hash: fnvOffset}
	r.book(&position{side: long, entry: 100}, 1, 101) // +100 bps - 10
	r.book(&position{side: short, entry: 100}, 2, 101)
	if r.Trades != 2 || r.Wins != 1 || math.Abs(r.NetBps+20) > 1e-9 {
		t.Errorf("got %+v", r)
	}
}

// wave returns a synthetic trending and oscillating series that produces trades.
func wave(symbol string, n int) *market.Series {
	s := &market.Series{Symbol: symbol}
	prev := 100.0
	for i := range n {
		c := 100 + 10*math.Sin(float64(i)/70) + math.Sin(float64(i)/3)
		s.Open = append(s.Open, prev)
		s.High = append(s.High, math.Max(prev, c)+0.1)
		s.Low = append(s.Low, math.Min(prev, c)-0.1)
		s.Close = append(s.Close, c)
		prev = c
	}
	return s
}

func TestRunIsIndependentOfThreads(t *testing.T) {
	// The last symbol is shorter than every warm-up and must simply not trade.
	series := []*market.Series{wave("A", 1500), wave("B", 900), wave("C", 3)}
	settings := Grid(200)
	want := Run(series, settings, 1)
	if Total(want).Trades == 0 {
		t.Fatal("the synthetic series gave no trade")
	}
	if want[2] != (Result{Hash: fnvOffset}) {
		t.Errorf("short series = %+v, want no trade", want[2])
	}
	for _, threads := range []int{2, 7, 100} {
		if got := Run(series, settings, threads); !slices.Equal(got, want) {
			t.Errorf("%d threads: results differ from 1 thread", threads)
		}
	}
}
