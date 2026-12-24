package main

import (
	"errors"
	"testing"
)

func TestParseArgs(t *testing.T) {
	got, err := parseArgs([]string{"data", "out.txt", "10", "16"})
	if want := (config{"data", "out.txt", 10, 16}); err != nil || got != want {
		t.Errorf("got %+v, %v; want %+v", got, err, want)
	}
	got, err = parseArgs([]string{"data", "out.txt", "1"})
	if err != nil || got.step != 1 {
		t.Errorf("default step: got %+v, %v", got, err)
	}
}

func TestParseArgsErrors(t *testing.T) {
	for _, args := range [][]string{
		{}, {"d", "o"}, {"d", "o", "1", "1", "1"}, {"d", "o", "0"}, {"d", "o", "x"},
		{"d", "o", "1", "0"}, {"d", "o", "1", "1.5"}, {"d", "o", "-2"},
	} {
		if _, err := parseArgs(args); !errors.Is(err, errUsage) {
			t.Errorf("parseArgs(%q) error = %v, want errUsage", args, err)
		}
	}
}
