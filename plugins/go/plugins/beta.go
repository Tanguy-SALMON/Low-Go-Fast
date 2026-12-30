package main

import "slices"

func Evaluate(closes []float64) float64 { return slices.Max(closes) }
