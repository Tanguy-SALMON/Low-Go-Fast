// Package market loads the candle files of the benchmark (SPEC section 3).
package market

import (
	"bytes"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"strings"
)

// fieldCount is the number of comma-separated fields of a candle line:
// ts, open, high, low, close, volume.
const fieldCount = 6

// maxDigits is the largest number of significant digits, and of digits after
// the dot, for which the integer and the power of ten are both exact float64s.
const maxDigits = 15

// pow10 holds the exact powers of ten a price may be divided by.
var pow10 = [maxDigits + 1]float64{
	1e0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15,
}

// Errors returned (wrapped with their position) for an invalid candle file.
var (
	ErrFieldCount = errors.New("wrong field count")
	ErrNumber     = errors.New("invalid number")
	ErrTimestamp  = errors.New("invalid timestamp")
	ErrOrder      = errors.New("timestamp not strictly increasing")
	ErrVolume     = errors.New("empty volume")
)

// Series is the candles of one symbol, one slice per price field. All slices
// have the same length and are read-only once loaded.
type Series struct {
	Symbol string
	Open   []float64
	High   []float64
	Low    []float64
	Close  []float64
}

// Len returns the number of candles.
func (s *Series) Len() int { return len(s.Close) }

// LoadDir loads every regular *.csv file of dir, in byte order of file name.
func LoadDir(dir string) ([]*Series, error) {
	entries, err := os.ReadDir(dir) // sorted by file name
	if err != nil {
		return nil, fmt.Errorf("list candles: %w", err)
	}
	var all []*Series
	for _, entry := range entries {
		symbol, isCSV := strings.CutSuffix(entry.Name(), ".csv")
		if !isCSV || !entry.Type().IsRegular() {
			continue
		}
		data, err := os.ReadFile(filepath.Join(dir, entry.Name()))
		if err != nil {
			return nil, fmt.Errorf("read candles: %w", err)
		}
		series, err := Parse(symbol, data)
		if err != nil {
			return nil, fmt.Errorf("parse %s: %w", entry.Name(), err)
		}
		all = append(all, series)
	}
	if len(all) == 0 {
		return nil, fmt.Errorf("no .csv file in %s", dir)
	}
	return all, nil
}

// Parse reads the content of one candle file. Empty lines are skipped; any
// other deviation from the format is an error.
func Parse(symbol string, data []byte) (*Series, error) {
	capacity := bytes.Count(data, []byte{'\n'}) + 1
	s := &Series{
		Symbol: symbol,
		Open:   make([]float64, 0, capacity),
		High:   make([]float64, 0, capacity),
		Low:    make([]float64, 0, capacity),
		Close:  make([]float64, 0, capacity),
	}
	var lastTS int64
	for lineNo := 1; len(data) > 0; lineNo++ {
		var line []byte
		line, data, _ = bytes.Cut(data, []byte{'\n'})
		line = bytes.TrimSuffix(line, []byte{'\r'})
		if len(line) == 0 {
			continue
		}
		ts, prices, err := parseLine(line)
		if err != nil {
			return nil, fmt.Errorf("line %d: %w", lineNo, err)
		}
		if s.Len() > 0 && ts <= lastTS {
			return nil, fmt.Errorf("line %d: %w", lineNo, ErrOrder)
		}
		lastTS = ts
		s.Open = append(s.Open, prices[0])
		s.High = append(s.High, prices[1])
		s.Low = append(s.Low, prices[2])
		s.Close = append(s.Close, prices[3])
	}
	return s, nil
}

// parseLine splits one candle line and returns its timestamp and its open,
// high, low and close.
func parseLine(line []byte) (ts int64, prices [4]float64, err error) {
	var fields [fieldCount][]byte
	rest, more := line, true
	for i := range fields {
		if !more {
			return 0, prices, ErrFieldCount
		}
		fields[i], rest, more = bytes.Cut(rest, []byte{','})
	}
	if more {
		return 0, prices, ErrFieldCount
	}
	if ts, err = parseTimestamp(fields[0]); err != nil {
		return 0, prices, err
	}
	for i := range prices {
		if prices[i], err = ParseDecimal(fields[i+1]); err != nil {
			return 0, prices, err
		}
	}
	if len(fields[fieldCount-1]) == 0 {
		return 0, prices, ErrVolume
	}
	return ts, prices, nil
}

// parseTimestamp parses a decimal integer with an optional minus sign.
func parseTimestamp(field []byte) (int64, error) {
	if len(field) > 0 && field[0] == '+' { // accepted by strconv, not by the format
		return 0, fmt.Errorf("%w: %q", ErrTimestamp, field)
	}
	ts, err := strconv.ParseInt(string(field), 10, 64)
	if err != nil {
		return 0, fmt.Errorf("%w: %q", ErrTimestamp, field)
	}
	return ts, nil
}

// ParseDecimal parses [-]digits[.digits] exactly: all digits are read as one
// integer, which is then divided once by the power of ten of the decimals.
// Both operands are exact, so the result is the correctly rounded value.
func ParseDecimal(field []byte) (float64, error) {
	digits, negative := bytes.CutPrefix(field, []byte{'-'})
	whole, decimals, hasDot := bytes.Cut(digits, []byte{'.'})
	if len(whole) == 0 || (hasDot && len(decimals) == 0) || len(decimals) > maxDigits {
		return 0, fmt.Errorf("%w: %q", ErrNumber, field)
	}
	mantissa, ok := appendDigits(0, whole)
	if ok {
		mantissa, ok = appendDigits(mantissa, decimals)
	}
	if !ok {
		return 0, fmt.Errorf("%w: %q", ErrNumber, field)
	}
	value := float64(mantissa)
	if len(decimals) > 0 {
		value /= pow10[len(decimals)]
	}
	if negative {
		value = -value
	}
	return value, nil
}

// appendDigits appends decimal digits to mantissa. It reports false on a
// non-digit or when the result needs more than maxDigits significant digits.
func appendDigits(mantissa int64, digits []byte) (int64, bool) {
	const limit = 1_000_000_000_000_000 // 10^maxDigits
	for _, c := range digits {
		if c < '0' || c > '9' {
			return 0, false
		}
		mantissa = mantissa*10 + int64(c-'0')
		if mantissa >= limit {
			return 0, false
		}
	}
	return mantissa, true
}
