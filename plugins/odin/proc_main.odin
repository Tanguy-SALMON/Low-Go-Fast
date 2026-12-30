package plugin

// stand-alone form of a plugin: one line of closes in, one value out
import "core:bufio"
import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"

main :: proc() {
	lines: bufio.Scanner
	bufio.scanner_init(&lines, os.to_stream(os.stdin))
	for bufio.scanner_scan(&lines) {
		closes: [256]f64
		n: i64
		text := bufio.scanner_text(&lines)
		for word in strings.fields_iterator(&text) {
			closes[n] = strconv.parse_f64(word) or_break
			n += 1
		}
		fmt.println(evaluate(raw_data(closes[:]), n))
	}
}
