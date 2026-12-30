package main

func Evaluate(closes []float64) float64 {
	sum := 0.0
	for _, c := range closes {
		sum += c
	}
	return sum / float64(len(closes))
}
