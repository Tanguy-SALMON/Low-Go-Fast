// Plugin host in Odin: core:dynlib. Contract and modes: ../SPEC.md
package host

import "core:bufio"
import "core:fmt"
import "core:os"
import "core:slice"
import "core:strconv"
import "core:strings"
import "core:sys/posix"
import "core:time"

import "core:dynlib"

Evaluate :: proc "c" (closes: [^]f64, count: i64) -> f64
Plugin :: struct {
	name: string,
	info: os.File_Info, // its strings die with the temporary allocator; only inode, size and time are read
	lib:  dynlib.Library,
	fn:   Evaluate,
	seen: bool,
}

EXT :: "." + dynlib.LIBRARY_FILE_EXTENSION
COUNT :: 8
closes := [COUNT]f64{100, 102, 101, 105, 107, 106, 110, 109}

load :: proc(path: string) -> (lib: dynlib.Library, fn: Evaluate) {
	ok: bool
	if lib, ok = dynlib.load_library(path); !ok { return nil, nil }
	fn = Evaluate(dynlib.symbol_address(lib, "evaluate"))
	if fn == nil {
		dynlib.unload_library(lib)
		lib = nil
	}
	return
}

// A replaced plugin loaded from its own path keeps answering with the old code: macOS never unloads
// a library with thread-local variables, and Odin's runtime has some. Hence a name never used before.
load_copy :: proc(path: string) -> (lib: dynlib.Library, fn: Evaluate, err: os.Error) {
	@(static) n: int
	n += 1
	copy := fmt.tprintf("%s/plugcopy/%d-%d%s", os.get_env("OUT", context.temp_allocator), os.get_pid(), n, EXT)
	os.copy_file(copy, path) or_return
	lib, fn = load(copy)
	os.remove(copy) // once mapped, the file needs no name
	return
}

// the plugin files of a folder sorted by name, in the temporary allocator
scan :: proc(dir: string) -> []os.File_Info {
	all, _ := os.read_all_directory_by_path(dir, context.temp_allocator)
	found := make([dynamic]os.File_Info, context.temp_allocator)
	for f in all {
		if strings.has_suffix(f.name, EXT) && f.name[0] != '.' { append(&found, f) }
	}
	slice.sort_by(found[:], proc(a, b: os.File_Info) -> bool { return a.name < b.name })
	return found[:]
}

watch :: proc(dir: string) {
	all: [dynamic]Plugin
	last := strings.clone("?")
	for first := true; ; first = false {
		for &p in all { p.seen = false }
		for f in scan(dir) {
			name := strings.trim_suffix(f.name, EXT)
			k := 0
			for k < len(all) && all[k].name != name { k += 1 }
			if k == len(all) { append(&all, Plugin{name = strings.clone(name)}) }
			p := &all[k]
			p.seen = true
			if p.info.inode == f.inode && p.info.size == f.size && p.info.modification_time == f.modification_time { continue }
			if p.lib != nil { dynlib.unload_library(p.lib) }
			p.info = f
			err: os.Error
			p.lib, p.fn, err = load_copy(f.fullpath)
			switch {
			case err != nil:  fmt.println("loadfail", name, err)
			case p.fn == nil: fmt.println("loadfail", name, dynlib.last_error())
			case:             fmt.println("load", name)
			}
		}
		#reverse for p, i in all {
			if p.seen { continue }
			if p.lib != nil { dynlib.unload_library(p.lib) }
			fmt.println("unload", p.name)
			delete(p.name)
			ordered_remove(&all, i)
		}
		slice.sort_by(all[:], proc(a, b: Plugin) -> bool { return a.name < b.name })
		line := strings.builder_make(context.temp_allocator)
		strings.write_string(&line, "tick")
		for p in all {
			if p.fn != nil { fmt.sbprintf(&line, " %s=%v", p.name, p.fn(raw_data(&closes), COUNT)) }
		}
		if now := strings.to_string(line); now != last {
			fmt.println(now)
			delete(last)
			last = strings.clone(now)
		}
		if first { fmt.println("ready") }
		free_all(context.temp_allocator)
		time.sleep(50 * time.Millisecond)
	}
}

mark :: proc(label: string) {
	fmt.println("mark", label)
	b: [64]byte
	if n, _ := os.read(os.stdin, b[:]); n <= 0 { os.exit(1) }
}

must_load :: proc(path: string) -> (lib: dynlib.Library, fn: Evaluate) {
	lib, fn = load(path)
	if fn == nil {
		fmt.println("loadfail", path, dynlib.last_error())
		os.exit(1)
	}
	return
}

once :: proc(path: string) -> f64 {
	lib, fn := must_load(path)
	v := fn(raw_data(&closes), COUNT)
	dynlib.unload_library(lib)
	return v
}

us :: proc(d: time.Duration) -> f64 { return time.duration_microseconds(d) }

first_static :: proc "c" (c: [^]f64, n: i64) -> f64 { return c[0] }

sink: f64
per_call :: proc(fn: Evaluate) -> f64 {
	best := max(f64)
	for _ in 0 ..< 5 {
		n, t := 0, time.Duration(0)
		for t0 := time.tick_now(); t < 100 * time.Millisecond; t = time.tick_since(t0) {
			for i in 0 ..< 1_000_000 {
				closes[0] = f64(i)
				sink += fn(raw_data(&closes), COUNT)
			}
			n += 1_000_000
		}
		best = min(best, f64(time.duration_nanoseconds(t)) / f64(n))
	}
	return best
}
static_per_call :: proc() -> f64 { // same loop, direct call
	best := max(f64)
	for _ in 0 ..< 5 {
		n, t := 0, time.Duration(0)
		for t0 := time.tick_now(); t < 100 * time.Millisecond; t = time.tick_since(t0) {
			for i in 0 ..< 1_000_000 {
				closes[0] = f64(i)
				sink += #force_no_inline first_static(raw_data(&closes), COUNT)
			}
			n += 1_000_000
		}
		best = min(best, f64(time.duration_nanoseconds(t)) / f64(n))
	}
	return best
}

Child :: struct { process: os.Process, input: ^os.File, output: bufio.Reader }
start :: proc(exe: string) -> (c: Child) {
	child_in, to_child, err1 := os.pipe()
	from_child, child_out, err2 := os.pipe()
	err3: os.Error
	c.process, err3 = os.process_start({command = {exe}, stdin = child_in, stdout = child_out, stderr = os.stderr})
	if err1 != nil || err2 != nil || err3 != nil {
		fmt.println("cannot start", exe, err1, err2, err3)
		os.exit(1)
	}
	os.close(child_in)
	os.close(child_out)
	c.input = to_child
	bufio.reader_init(&c.output, os.to_stream(from_child))
	return
}
ask :: proc(c: ^Child) -> (v: f64, ok: bool) {
	b: [512]byte
	line := strings.builder_from_bytes(b[:])
	for x in closes { fmt.sbprint(&line, x, "") }
	strings.write_byte(&line, '\n')
	if _, err := os.write(c.input, line.buf[:]); err != nil { return }
	answer, err := bufio.reader_read_slice(&c.output, '\n')
	if err != nil { return }
	return strconv.parse_f64(strings.trim_space(string(answer)))
}

main :: proc() {
	args := os.args
	if len(args) < 3 { os.exit(2) }
	sum: f64
	switch args[1] {
	case "watch":
		watch(args[2])
	case "cycles":
		fleet := scan(args[2])
		for _ in 0 ..< 10 { sum += once(fleet[0].fullpath) }
		mark("warm")
		for f in fleet { sum += once(f.fullpath) }
		mark("c100")
		for _ in 0 ..< 9 { for f in fleet { sum += once(f.fullpath) } }
		mark("c1000")
		fmt.printfln("sum %.6f", sum)
	case "many":
		fleet := scan(args[2])
		mark("empty")
		for f in fleet {
			_, fn := must_load(f.fullpath)
			sum += fn(raw_data(&closes), COUNT)
		}
		mark("loaded")
		fmt.printfln("sum %.6f", sum)
	case "bench":
		if len(args) < 4 { os.exit(2) }
		times: [dynamic]time.Duration
		for f in scan(args[2]) {
			t0 := time.tick_now()
			lib, fn := must_load(f.fullpath)
			sum += fn(raw_data(&closes), COUNT)
			append(&times, time.tick_since(t0))
			dynlib.unload_library(lib)
		}
		slice.sort(times[:])
		fmt.printfln("load_us %.3f", us(times[len(times) / 2]))
		_, fn := must_load(args[3])
		fmt.printfln("static_ns %.3f", static_per_call())
		fmt.printfln("call_ns %.3f", per_call(fn))
	case "proc":
		if len(args) < 4 { os.exit(2) }
		posix.signal(.SIGPIPE, auto_cast posix.SIG_IGN)
		good := start(args[2])
		v, ok := ask(&good)
		if !ok { os.exit(1) }
		fmt.printfln("value %v", v)
		times: [2000]time.Duration
		for &t in times {
			t0 := time.tick_now()
			ask(&good)
			t = time.tick_since(t0)
		}
		slice.sort(times[:])
		fmt.printfln("proc_us %.3f", us(times[1000]))
		bad := start(args[3])
		if _, alive := ask(&bad); !alive {
			state, _ := os.process_wait(bad.process)
			fmt.printfln("survived child ended by signal %d", state.signal)
		}
		if v, ok = ask(&good); ok { fmt.printfln("value %v", v) }
		os.close(good.input)
	}
}
