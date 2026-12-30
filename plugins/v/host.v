// Plugin host in V: vlib's dl (dlopen). Contract and modes: ../SPEC.md
module main

import dl
import os
import time

// vlib's C.stat calls the nanoseconds st_mtimensec, the macOS header does not
#define st_mtimensec st_mtimespec.tv_nsec

type Evaluate = fn (closes &f64, count i64) f64

const closes = [f64(100), 102, 101, 105, 107, 106, 110, 109]!
const copies = os.join_path(os.getenv_opt('OUT') or { '.' }, 'plugcopy')

fn C.stat(path &char, buf &C.stat) i32

struct Stamp {
	inode u64
	sec   i64
	nsec  i64
	size  i64
}

@[heap]
struct Plugin {
	name  string
	stamp Stamp
mut:
	lib      voidptr
	evaluate Evaluate = unsafe { nil }
	failed   string
}

// stamp_of goes through stat(2): os.stat gives the date in whole seconds.
fn stamp_of(path string) ?Stamp {
	mut st := C.stat{}
	if C.stat(&char(path.str), &st) != 0 {
		return none
	}
	return Stamp{st.st_ino, st.st_mtime, st.st_mtimensec, st.st_size}
}

fn open(path string) !(voidptr, Evaluate) {
	lib := dl.open_opt(path, dl.rtld_now | dl.rtld_local)!
	address := dl.sym_opt(lib, 'evaluate') or {
		dl.close(lib)
		return err
	}
	return lib, Evaluate(address)
}

// open_copy gives each load a new name: macOS never unloads a V library (thread-local variables),
// so that dlopen on a file overwritten in place would answer with the old version.
fn open_copy(path string, n int) !(voidptr, Evaluate) {
	fresh := os.join_path(copies, '${n}${dl.dl_ext}')
	os.cp(path, fresh)!
	return open(fresh)!
}

fn list(dir string) []string {
	mut files := (os.ls(dir) or { []string{} }).filter(it.ends_with(dl.dl_ext) && !it.starts_with('.'))
	files.sort()
	return files.map(os.join_path(dir, it))
}

// call stops a panic if the plugin raises it in the runtime of the host.
fn (mut p Plugin) call() f64 {
	defer {
		if why := recover() {
			p.failed = why
		}
	}
	return p.evaluate(&closes[0], closes.len)
}

fn watch(dir string) {
	mut all := map[string]&Plugin{}
	mut last := ''
	mut loads := 0
	for first := true; true; first = false {
		files := list(dir)
		names := files.map(os.file_name(it).all_before_last('.'))
		for name in all.keys() {
			if name !in names {
				dl.close(all[name] or { continue }.lib)
				all.delete(name)
				println('unload ${name}')
			}
		}
		for i, path in files {
			name := names[i]
			stamp := stamp_of(path) or { continue }
			if old := all[name] {
				if old.stamp == stamp {
					continue
				}
				dl.close(old.lib)
			}
			mut p := &Plugin{
				name:  name
				stamp: stamp
			}
			all[name] = p
			loads++
			p.lib, p.evaluate = open_copy(path, loads) or {
				p.failed = err.msg()
				println('loadfail ${name} ${err.msg()}')
				continue
			}
			println('load ${name}')
		}
		mut line := 'tick'
		for name in names {
			mut p := all[name] or { continue }
			if p.failed != '' {
				continue
			}
			v := p.call()
			if p.failed != '' {
				println('error ${name} ${p.failed}')
				continue
			}
			line += ' ${name}=${v}'
		}
		if line != last {
			println(line)
			last = line
		}
		if first {
			println('ready')
		}
		time.sleep(50 * time.millisecond)
	}
}

fn mark(label string) {
	println('mark ${label}')
	os.get_raw_line()
}

fn cycles(dir string) ! {
	fleet := list(dir)
	mut sum := 0.0
	mut n := 0
	once := fn [mut n] (path string) !f64 {
		n++
		lib, evaluate := open_copy(path, n)!
		v := evaluate(&closes[0], closes.len)
		dl.close(lib)
		return v
	}
	for _ in 0 .. 10 {
		sum += once(fleet[0])!
	}
	mark('warm')
	for path in fleet {
		sum += once(path)!
	}
	mark('c100')
	for _ in 0 .. 9 {
		for path in fleet {
			sum += once(path)!
		}
	}
	mark('c1000')
	println('sum ${sum}')
}

fn many(dir string) ! {
	fleet := list(dir)
	mut sum := 0.0
	mark('empty')
	for path in fleet {
		_, evaluate := open(path)!
		sum += evaluate(&closes[0], closes.len)
	}
	mark('loaded')
	println('sum ${sum}')
}

@[noinline]
fn first_static(c &f64, _count i64) f64 {
	return unsafe { c[0] }
}

// ns_per_call is inlined in its two callers, so that the static call is a direct one.
@[inline]
fn ns_per_call(evaluate Evaluate) f64 {
	mut c := closes
	mut sum := 0.0
	mut best := 1e18
	for _ in 0 .. 5 {
		start := time.sys_mono_now()
		mut calls := 0
		mut spent := u64(0)
		for spent < 100_000_000 {
			for i in 0 .. 1_000_000 {
				c[0] = f64(i)
				sum += evaluate(&c[0], c.len)
			}
			calls += 1_000_000
			spent = time.sys_mono_now() - start
		}
		best = f64_min(best, f64(spent) / f64(calls))
	}
	if sum == 0 {
		println('nothing was called')
	}
	return best
}

fn median_us(mut ns []u64) f64 {
	ns.sort()
	return f64(ns[ns.len / 2]) / 1000
}

fn bench(dir string, first string) ! {
	mut times := []u64{}
	for path in list(dir) {
		start := time.sys_mono_now()
		lib, evaluate := open(path)!
		v := evaluate(&closes[0], closes.len)
		times << time.sys_mono_now() - start
		assert v == 105
		dl.close(lib)
	}
	println('load_us ${median_us(mut times)}')
	_, evaluate := open(first)!
	println('static_ns ${ns_per_call(first_static)}')
	println('call_ns ${ns_per_call(evaluate)}')
}

fn spawn_child(program string) &os.Process {
	mut p := os.new_process(program)
	p.set_redirect_stdio()
	p.run()
	return p
}

fn ask(mut p os.Process) ?f64 {
	mut line := ''
	for c in closes {
		line += '${c} '
	}
	os.fd_write(p.stdio_fd[0], line + '\n')
	mut answer := ''
	for !answer.ends_with('\n') {
		part, n := os.fd_read(p.stdio_fd[1], 256) // waits, where Process.stdout_read does not
		if n <= 0 {
			return none
		}
		answer += part
	}
	return answer.f64()
}

fn proc(good_program string, bad_program string) ? {
	os.signal_ignore(.pipe)
	mut good := spawn_child(good_program)
	println('value ${ask(mut good)?}')
	mut times := []u64{}
	for _ in 0 .. 2000 {
		t := time.sys_mono_now()
		ask(mut good)?
		times << time.sys_mono_now() - t
	}
	println('proc_us ${median_us(mut times)}')
	mut bad := spawn_child(bad_program)
	if v := ask(mut bad) {
		println('the bad program answered ${v}')
		return
	}
	bad.wait()
	println('survived child ${bad.status} with code ${bad.code} ${bad.err}')
	println('value ${ask(mut good)?}')
	good.stdin_close()
	good.wait()
}

fn main() {
	unbuffer_stdout()
	args := os.args[1..]
	if args.len < 2 {
		exit(2)
	}
	if args[0] in ['watch', 'cycles'] { // copies of the previous run
		os.rmdir_all(copies) or {}
		os.mkdir_all(copies)!
	}
	match args[0] {
		'watch' { watch(args[1]) }
		'cycles' { cycles(args[1])! }
		'many' { many(args[1])! }
		'bench' { bench(args[1], args[2])! }
		'proc' { proc(args[1], args[2]) or { exit(1) } }
		else { exit(2) }
	}
}
