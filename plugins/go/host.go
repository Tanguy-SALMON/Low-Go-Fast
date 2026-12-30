// Plugin host in Go: the standard plugin package. Contract and modes: ../SPEC.md
package main

import (
	"bufio"
	"crypto/sha256"
	"fmt"
	"io"
	"maps"
	"os"
	"os/exec"
	"path/filepath"
	"plugin"
	"slices"
	"strconv"
	"strings"
	"syscall"
	"time"
)

const ext = ".so"

type evaluateFunc = func([]float64) float64

var closes = []float64{100, 102, 101, 105, 107, 106, 110, 109}

func load(path string) (evaluateFunc, error) {
	lib, err := plugin.Open(path)
	if err != nil {
		return nil, err
	}
	symbol, err := lib.Lookup("Evaluate") // only exported names can be looked up
	if err != nil {
		return nil, err
	}
	evaluate, ok := symbol.(evaluateFunc)
	if !ok {
		return nil, fmt.Errorf("Evaluate is a %T", symbol)
	}
	return evaluate, nil
}

// call turns a panic of the plugin into an error.
func call(evaluate evaluateFunc) (value float64, err error) {
	defer func() {
		if r := recover(); r != nil {
			err = fmt.Errorf("panic: %v", r)
		}
	}()
	return evaluate(closes), nil
}

type fingerprint struct {
	inode uint64
	mtime syscall.Timespec
	size  int64
}

type loaded struct {
	print    fingerprint
	evaluate evaluateFunc // nil after a failure
}

// opened keeps every build by content: Go refuses to open the same build twice.
var opened = map[[32]byte]evaluateFunc{}

// loadCopy loads a copy with a name of its own: Open answers the first version again for a path it has seen.
func loadCopy(path, name string, serial int) (evaluateFunc, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	key := sha256.Sum256(data)
	if evaluate := opened[key]; evaluate != nil {
		return evaluate, nil // its globals keep their values
	}
	copied := filepath.Join(os.Getenv("OUT"), "plugcopy", fmt.Sprintf("%s-%d-%d%s", name, os.Getpid(), serial, ext))
	if err := os.WriteFile(copied, data, 0o755); err != nil {
		return nil, err
	}
	defer os.Remove(copied)
	evaluate, err := load(copied)
	if err == nil {
		opened[key] = evaluate
	}
	return evaluate, err
}

func watch(folder string) {
	plugins := map[string]*loaded{}
	last, serial := "", 0
	for first := true; ; first = false {
		present := map[string]bool{}
		for _, path := range list(folder) {
			var st syscall.Stat_t
			if syscall.Stat(path, &st) != nil {
				continue
			}
			name := strings.TrimSuffix(filepath.Base(path), ext)
			present[name] = true
			print := fingerprint{st.Ino, st.Mtimespec, st.Size}
			if p := plugins[name]; p != nil && p.print == print {
				continue
			}
			serial++
			evaluate, err := loadCopy(path, name, serial)
			plugins[name] = &loaded{print, evaluate}
			if err != nil {
				fmt.Println("loadfail", name, oneLine(err))
			} else {
				fmt.Println("load", name)
			}
		}
		line := "tick"
		for _, name := range slices.Sorted(maps.Keys(plugins)) {
			p := plugins[name]
			if !present[name] {
				delete(plugins, name) // forgotten, not unloaded: Go cannot
				fmt.Println("unload", name)
			} else if p.evaluate != nil {
				if value, err := call(p.evaluate); err != nil {
					p.evaluate = nil
					fmt.Println("error", name, oneLine(err))
				} else {
					line += " " + name + "=" + decimal(value)
				}
			}
		}
		if line != last {
			fmt.Println(line)
			last = line
		}
		if first {
			fmt.Println("ready")
		}
		time.Sleep(50 * time.Millisecond)
	}
}

func oneLine(err error) string       { return strings.Join(strings.Fields(err.Error()), " ") }
func decimal(v float64) string       { return strconv.FormatFloat(v, 'f', -1, 64) }
func micros(d time.Duration) float64 { return float64(d.Nanoseconds()) / 1000 }

func list(folder string) []string {
	files, err := filepath.Glob(filepath.Join(folder, "[^.]*"+ext))
	check(err)
	return files
}

func check(err error) {
	if err != nil {
		fmt.Println("failed", oneLine(err))
		os.Exit(1)
	}
}

func mustLoad(path string) evaluateFunc {
	evaluate, err := load(path)
	check(err)
	return evaluate
}

var stdin = bufio.NewReader(os.Stdin)

func mark(label string) {
	fmt.Println("mark", label)
	_, err := stdin.ReadString('\n')
	check(err)
}

func cycles(folder string) {
	files, sum := list(folder), 0.0
	once := func(path string) { sum += mustLoad(path)(closes) } // no unload exists: a second Open answers the plugin already there
	for range 10 {
		once(files[0])
	}
	mark("warm")
	for round := range 10 {
		for _, path := range files {
			once(path)
		}
		if round == 0 {
			mark("c100")
		}
	}
	mark("c1000")
	fmt.Println("sum", decimal(sum))
}

func many(folder string) {
	files, sum := list(folder), 0.0
	mark("empty")
	for _, path := range files {
		sum += mustLoad(path)(closes)
	}
	mark("loaded")
	fmt.Println("sum", decimal(sum))
}

//go:noinline
func firstStatic(closes []float64) float64 { return closes[0] }

var sink float64

func perCall(loop func(n int)) float64 {
	best := 1e18
	for range 5 {
		n, start := 0, time.Now()
		for time.Since(start) < 100*time.Millisecond {
			loop(1_000_000)
			n += 1_000_000
		}
		best = min(best, float64(time.Since(start).Nanoseconds())/float64(n))
	}
	return best
}

func bench(folder, first string) {
	var times []time.Duration
	for _, path := range list(folder) {
		start := time.Now()
		sink += mustLoad(path)(closes)
		times = append(times, time.Since(start))
	}
	slices.Sort(times)
	fmt.Println("load_us", decimal(micros(times[len(times)/2])))
	evaluate := mustLoad(first)
	fmt.Println("static_ns", decimal(perCall(func(n int) {
		for i := range n {
			closes[0] = float64(i)
			sink += firstStatic(closes)
		}
	})))
	fmt.Println("call_ns", decimal(perCall(func(n int) {
		for i := range n {
			closes[0] = float64(i)
			sink += evaluate(closes)
		}
	})))
}

type child struct {
	cmd *exec.Cmd
	in  io.Writer
	out *bufio.Reader
}

func start(program string) child {
	cmd := exec.Command(program)
	in, err := cmd.StdinPipe()
	check(err)
	out, err := cmd.StdoutPipe()
	check(err)
	check(cmd.Start())
	return child{cmd, in, bufio.NewReader(out)}
}

func (c child) ask() (float64, error) {
	line := strings.Trim(fmt.Sprint(closes), "[]") + "\n"
	if _, err := io.WriteString(c.in, line); err != nil {
		return 0, err
	}
	answer, err := c.out.ReadString('\n')
	if err != nil {
		return 0, err
	}
	return strconv.ParseFloat(strings.TrimSpace(answer), 64)
}

func proc(good, bad string) {
	g := start(good)
	value, err := g.ask()
	check(err)
	fmt.Println("value", decimal(value))
	times := make([]time.Duration, 2000)
	for i := range times {
		start := time.Now()
		_, err := g.ask()
		check(err)
		times[i] = time.Since(start)
	}
	slices.Sort(times)
	fmt.Println("proc_us", decimal(micros(times[len(times)/2])))
	b := start(bad)
	if _, err := b.ask(); err != nil {
		fmt.Println("survived", err, "then", b.cmd.Wait())
	}
	value, err = g.ask()
	check(err)
	fmt.Println("value", decimal(value))
}

func main() {
	args := os.Args[1:]
	switch {
	case len(args) == 2 && args[0] == "watch":
		watch(args[1])
	case len(args) == 2 && args[0] == "cycles":
		cycles(args[1])
	case len(args) == 2 && args[0] == "many":
		many(args[1])
	case len(args) == 3 && args[0] == "bench":
		bench(args[1], args[2])
	case len(args) == 3 && args[0] == "proc":
		proc(args[1], args[2])
	default:
		fmt.Fprintln(os.Stderr, "usage: host watch|cycles|many <folder>, bench <folder> <first>, proc <good> <bad>")
		os.Exit(2)
	}
}
