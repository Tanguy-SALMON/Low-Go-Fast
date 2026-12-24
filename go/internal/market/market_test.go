package market

import (
	"errors"
	"math"
	"os"
	"path/filepath"
	"testing"
)

func TestParseDecimal(t *testing.T) {
	tests := []struct {
		in   string
		want float64
	}{
		{"0", 0}, {"12", 12}, {"0.1902", 0.1902}, {"78151.78", 78151.78}, {"-1.5", -1.5},
		{"0.07464", 0.07464}, {"007.50", 7.5}, {"123456789012345", 123456789012345},
		{"0.000000000000001", 1e-15}, {"-0.0", math.Copysign(0, -1)},
	}
	for _, tt := range tests {
		got, err := ParseDecimal([]byte(tt.in))
		if err != nil {
			t.Errorf("ParseDecimal(%q): %v", tt.in, err)
		} else if math.Float64bits(got) != math.Float64bits(tt.want) {
			t.Errorf("ParseDecimal(%q) = %v, want %v", tt.in, got, tt.want)
		}
	}
}

func TestParseDecimalErrors(t *testing.T) {
	for _, in := range []string{
		"", "-", ".", "1.", ".5", "+1", "1e5", "1.2.3", " 1", "--1", "1.-2",
		"1234567890123456", "0.0000000000000001",
	} {
		if got, err := ParseDecimal([]byte(in)); !errors.Is(err, ErrNumber) {
			t.Errorf("ParseDecimal(%q) = %v, %v; want ErrNumber", in, got, err)
		}
	}
}

func TestParse(t *testing.T) {
	s, err := Parse("X", []byte("60,1,4,0.5,2,9\r\n\n180,2,5,1.5,3,8"))
	if err != nil {
		t.Fatal(err)
	}
	if s.Symbol != "X" || s.Len() != 2 {
		t.Fatalf("got symbol %q with %d candles", s.Symbol, s.Len())
	}
	if s.Open[1] != 2 || s.High[1] != 5 || s.Low[1] != 1.5 || s.Close[1] != 3 {
		t.Errorf("second candle = %v %v %v %v", s.Open[1], s.High[1], s.Low[1], s.Close[1])
	}
}

func TestParseErrors(t *testing.T) {
	tests := []struct {
		name, in string
		want     error
	}{
		{"too few fields", "60,1,1,1,1\n", ErrFieldCount},
		{"too many fields", "60,1,1,1,1,1,1\n", ErrFieldCount},
		{"bad timestamp", "6x,1,1,1,1,1\n", ErrTimestamp},
		{"plus sign", "+60,1,1,1,1,1\n", ErrTimestamp},
		{"bad price", "60,1,a,1,1,1\n", ErrNumber},
		{"empty volume", "60,1,1,1,1,\n", ErrVolume},
		{"repeated timestamp", "60,1,1,1,1,1\n60,1,1,1,1,1\n", ErrOrder},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if _, err := Parse("X", []byte(tt.in)); !errors.Is(err, tt.want) {
				t.Errorf("error = %v, want %v", err, tt.want)
			}
		})
	}
}

func TestLoadDir(t *testing.T) {
	dir := t.TempDir()
	for name, content := range map[string]string{
		"B.csv": "1,1,1,1,1,1\n", "A.csv": "1,2,2,2,2,1\n", "SHA256SUMS": "ignored",
	} {
		if err := os.WriteFile(filepath.Join(dir, name), []byte(content), 0o600); err != nil {
			t.Fatal(err)
		}
	}
	all, err := LoadDir(dir)
	if err != nil {
		t.Fatal(err)
	}
	if len(all) != 2 || all[0].Symbol != "A" || all[1].Symbol != "B" {
		t.Errorf("unexpected series: %+v", all)
	}
	if _, err := LoadDir(t.TempDir()); err == nil {
		t.Error("empty directory: want an error")
	}
}
