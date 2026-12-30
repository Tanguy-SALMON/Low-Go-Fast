// Stand-alone form of a plugin: one line of closes in, one value out.
package main

import (
	"bufio"
	"fmt"
	"os"
	"strconv"
	"strings"
)

func main() {
	for in := bufio.NewScanner(os.Stdin); in.Scan(); {
		var closes []float64
		for _, field := range strings.Fields(in.Text()) {
			v, err := strconv.ParseFloat(field, 64)
			if err != nil {
				fmt.Fprintln(os.Stderr, err)
				os.Exit(1)
			}
			closes = append(closes, v)
		}
		fmt.Println(strconv.FormatFloat(Evaluate(closes), 'f', -1, 64))
	}
}
