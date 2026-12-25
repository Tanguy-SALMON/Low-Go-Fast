TITLE (paste in the title field):
macOS: the signal stack of every ended thread is never unmapped (`sigaltstack(SS_DISABLE)` fails with ENOMEM), about 16 KB leaked per `spawn`

BODY (paste everything below this line):
----------------------------------------
**Describe the bug**

Each spawned thread gets an alternate signal stack. When the thread ends, `v_thread_signal_stack_leave` disables it and then calls `munmap`. On macOS the disable call fails because `ss_size` is 0, so `munmap` is skipped and the memory is kept until the process exits. A long-running program that spawns short threads grows without limit.

**Reproduction Steps**

```v
import os

fn work() {}

fn footprint() string {
	return os.exec(['/usr/bin/footprint', '-p', os.getpid().str()]).output.split_into_lines().filter(it.contains('phys_footprint:'))[0].trim_space()
}

fn main() {
	println(footprint())
	for _ in 0 .. 4 {
		for _ in 0 .. 5_000 {
			t := spawn work()
			t.wait()
		}
		println(footprint())
	}
}
```

**Expected Behavior**

The footprint stays flat: every thread was joined.

**Current Behavior**

```
phys_footprint: 2368 KB
phys_footprint: 81 MB
phys_footprint: 159 MB
phys_footprint: 237 MB
phys_footprint: 316 MB
```

The system call alone, in C:

```c
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <errno.h>
#include <sys/mman.h>

int main(void) {
	stack_t s = {0};
	s.ss_size = 65536;
	s.ss_sp = mmap(0, 65536, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0);
	printf("set %d\n", sigaltstack(&s, 0));
	stack_t d = {0};
	d.ss_flags = SS_DISABLE;
	int r = sigaltstack(&d, 0);
	printf("disable, ss_size 0: %d %s\n", r, r ? strerror(errno) : "");
	d.ss_size = MINSIGSTKSZ;
	printf("disable, ss_size MINSIGSTKSZ: %d\n", sigaltstack(&d, 0));
}
```

```
set 0
disable, ss_size 0: -1 Cannot allocate memory
disable, ss_size MINSIGSTKSZ: 0
```

**Possible Solution**

There are two ways to avoid the leak today. Both tested with the reproduction above (20,000 threads):

| Option | Memory after 20,000 threads | Cost |
|---|---|---|
| Default | 316 MB | leaks about 16 KB per thread |
| Build with `-d no_segfault_handler` | 2.5 MB | you lose V's crash handler |
| Keep 8 worker threads and send them jobs through a channel | 2.9 MB | you change your code |

Worker threads example (no build flag, the crash handler stays):

```v ignore
fn worker(jobs chan int, done chan bool) {
	for {
		_ := <-jobs or { break }
		done <- true // do the work before this line
	}
}

fn main() {
	jobs := chan int{}
	done := chan bool{}
	for _ in 0 .. 8 {
		spawn worker(jobs, done)
	}
	for i in 0 .. 20_000 {
		jobs <- i
		_ := <-done
	}
}
```

The fix in V itself:

In `vlib/builtin/segfault_handler_nix.c`, `v_thread_signal_stack_leave`:

```diff
 	ss.ss_flags = SS_DISABLE;
+	ss.ss_size = MINSIGSTKSZ; // macOS checks the size also with SS_DISABLE
 	if (sigaltstack(&ss, NULL) == 0) {
```

With this line the same program stays between 2400 KB and 2560 KB.

**Additional Information/Context**

Tested only on macOS arm64. I did not check Linux or the BSDs.

**V version:** V 0.5.3 e4c91e9 (also 08fef76 and f49c872)

**Environment details (`v doctor`)**

```
|V full version      |V 0.5.3 e4c91e9
|OS                  |macos, macOS, 27.2, 26B5101f
|Processor           |8 cpus, 64bit, little endian, Apple M1
|cc version          |Apple clang version 21.0.0 (clang-2100.3.34.2)
|clang version       |Apple clang version 21.0.0 (clang-2100.3.34.2)
|tcc version         |tcc version 0.9.28rc 2026-11-18 HEAD@0f004a08* (AArch64 Darwin)
|emcc version        |N/A
|glibc version       |N/A
```
