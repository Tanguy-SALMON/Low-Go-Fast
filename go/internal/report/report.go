// Package report formats and writes the results (SPEC section 8).
package report

import (
	"bufio"
	"fmt"
	"io"
	"math"
	"os"
	"strconv"

	"langbench/internal/backtest"
	"langbench/internal/market"
)

const header = "sid,symbol,fast,slow,slope_len,slope_min_c,brk,rsi_n,rsi_hi,kstop_t,ktgt_t,hold,trades,wins,net_bps,net_bits,hash\n"

// WriteFile writes the results file, overwriting path.
func WriteFile(path string, series []*market.Series, settings []backtest.Setting, results []backtest.Result) (err error) {
	f, err := os.Create(path)
	if err != nil {
		return fmt.Errorf("create results: %w", err)
	}
	defer func() {
		if closeErr := f.Close(); err == nil && closeErr != nil {
			err = fmt.Errorf("close results: %w", closeErr)
		}
	}()
	if err := Write(f, series, settings, results); err != nil {
		return fmt.Errorf("write results: %w", err)
	}
	return nil
}

// Write writes the header and one line per unit, in unit order.
func Write(out io.Writer, series []*market.Series, settings []backtest.Setting, results []backtest.Result) error {
	w := bufio.NewWriter(out)
	w.WriteString(header) // a bufio.Writer keeps its first error for Flush
	var line []byte
	for i := range results {
		line = appendLine(line[:0], series[i%len(series)].Symbol, &settings[i/len(series)], &results[i])
		w.Write(line)
	}
	return w.Flush()
}

// appendLine appends the results line of one unit.
func appendLine(b []byte, symbol string, s *backtest.Setting, r *backtest.Result) []byte {
	b = strconv.AppendInt(b, int64(s.ID), 10)
	b = append(b, ',')
	b = append(b, symbol...)
	for _, v := range [...]int{
		s.Fast, s.Slow, s.SlopeLen, s.SlopeMinC, s.Breakout, s.RSIPeriod, s.RSIHigh,
		s.StopTenth, s.TargetTenth, s.Hold, r.Trades, r.Wins,
	} {
		b = append(b, ',')
		b = strconv.AppendInt(b, int64(v), 10)
	}
	b = append(b, ',')
	b = AppendFixed6(b, r.NetBps)
	return fmt.Appendf(b, ",%016x,%016x\n", math.Float64bits(r.NetBps), uint64(r.Hash))
}

// AppendFixed6 appends x with 6 decimals. strconv rounds the exact binary value
// once, ties to even, and keeps the sign of negative zeros, as SPEC 8.4 requires;
// the unit tests check it on the SPEC's vectors and against exact arithmetic.
func AppendFixed6(b []byte, x float64) []byte {
	return strconv.AppendFloat(b, x, 'f', 6, 64)
}

// TotalLine returns the comparison line of the standard output.
func TotalLine(total backtest.Result) string {
	return fmt.Sprintf("trades=%d wins=%d net_bps=%s net_bits=%016x hash=%016x",
		total.Trades, total.Wins, AppendFixed6(nil, total.NetBps),
		math.Float64bits(total.NetBps), uint64(total.Hash))
}
