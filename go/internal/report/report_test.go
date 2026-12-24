package report

import (
	"bytes"
	"math"
	"math/big"
	"math/rand/v2"
	"testing"

	"langbench/internal/backtest"
	"langbench/internal/market"
)

func TestAppendFixed6Vectors(t *testing.T) {
	for _, tt := range []struct {
		in   float64
		want string
	}{
		{0.0078125, "0.007812"}, {-0.0078125, "-0.007812"},
		{2.5e-7, "0.000000"}, {-2.5e-7, "-0.000000"},
		{5e-7, "0.000000"}, {1.5e-6, "0.000002"},
		{123.4567885, "123.456789"},
		{math.Copysign(0, -1), "-0.000000"}, {0, "0.000000"},
		{1.0 / 3.0, "0.333333"},
	} {
		if got := string(AppendFixed6(nil, tt.in)); got != tt.want {
			t.Errorf("AppendFixed6(%v) = %s, want %s", tt.in, got, tt.want)
		}
	}
}

// exactFixed6 rounds the exact value of x to 6 decimals, ties to even, with
// integer arithmetic only.
func exactFixed6(x float64) string {
	scaled := new(big.Rat).SetFloat64(math.Abs(x))
	scaled.Mul(scaled, big.NewRat(1_000_000, 1))
	q, rem := new(big.Int).QuoRem(scaled.Num(), scaled.Denom(), new(big.Int))
	half := rem.Lsh(rem, 1).Cmp(scaled.Denom())
	if half > 0 || (half == 0 && q.Bit(0) == 1) {
		q.Add(q, big.NewInt(1))
	}
	s := new(big.Rat).SetFrac(q, big.NewInt(1_000_000)).FloatString(6)
	if math.Signbit(x) {
		return "-" + s
	}
	return s
}

func TestAppendFixed6IsExact(t *testing.T) {
	rng := rand.New(rand.NewPCG(1, 2))
	for range 100_000 {
		values := [...]float64{
			(rng.Float64() - 0.5) * 1e5,
			(rng.Float64() - 0.5) * 1e-5,
			float64(rng.IntN(1<<30)-1<<29) / 128, // exact ties: 7 decimals ending in 5
		}
		for _, x := range values {
			if got, want := string(AppendFixed6(nil, x)), exactFixed6(x); got != want {
				t.Fatalf("AppendFixed6(%x) = %s, want %s", x, got, want)
			}
		}
	}
}

func TestWrite(t *testing.T) {
	series := []*market.Series{{Symbol: "ADAUSDT"}}
	results := []backtest.Result{{
		Trades: 889, Wins: 378,
		NetBps: math.Float64frombits(0xc0c24ffabf22ab9f), Hash: 0x4c9841aff8c054e0,
	}}
	var out bytes.Buffer
	if err := Write(&out, series, backtest.Grid(backtest.GridSize), results); err != nil {
		t.Fatal(err)
	}
	want := header + "0,ADAUSDT,5,50,20,10,20,9,70,15,20,60,889,378,-9375.958958,c0c24ffabf22ab9f,4c9841aff8c054e0\n"
	if out.String() != want {
		t.Errorf("got %q, want %q", out.String(), want)
	}
}
