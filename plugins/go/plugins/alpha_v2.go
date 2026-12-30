package main

func Evaluate(closes []float64) float64 { return closes[len(closes)-1] - closes[0] }
