// Plugin host in Rust: dlopen declared by hand, no crate. Contract and modes: ../SPEC.md
use std::collections::BTreeMap;
use std::ffi::{CStr, CString, OsStr, c_char, c_int, c_void};
use std::fs;
use std::io::{BufRead, BufReader, Write};
use std::os::unix::{ffi::OsStrExt, fs::MetadataExt, process::ExitStatusExt};
use std::panic::catch_unwind;
use std::path::{Path, PathBuf};
use std::process::{Child, ChildStdin, ChildStdout, Command, Stdio};
use std::sync::atomic::{AtomicU32, Ordering::Relaxed};
use std::time::{Duration, Instant};

const CLOSES: [f64; 8] = [100., 102., 101., 105., 107., 106., 110., 109.];
const RTLD_NOW: c_int = 2;

unsafe extern "C" {
    fn dlopen(path: *const c_char, mode: c_int) -> *mut c_void;
    fn dlsym(lib: *mut c_void, name: *const c_char) -> *mut c_void;
    fn dlclose(lib: *mut c_void) -> c_int;
    fn dlerror() -> *const c_char;
}
type Evaluate = unsafe extern "C-unwind" fn(*const f64, i64) -> f64;

struct Plugin {
    lib: *mut c_void,
    evaluate: Evaluate,
}
impl Plugin {
    fn load(path: &Path) -> Result<Plugin, String> {
        let path = CString::new(path.as_os_str().as_bytes()).map_err(|e| e.to_string())?;
        unsafe {
            let lib = dlopen(path.as_ptr(), RTLD_NOW);
            if lib.is_null() {
                return Err(CStr::from_ptr(dlerror()).to_string_lossy().replace('\n', " "));
            }
            let f = dlsym(lib, c"evaluate".as_ptr());
            if f.is_null() {
                dlclose(lib);
                return Err("no function evaluate".into());
            }
            Ok(Plugin { lib, evaluate: std::mem::transmute::<*mut c_void, Evaluate>(f) })
        }
    }
    fn call(&self, closes: &[f64]) -> f64 {
        unsafe { (self.evaluate)(closes.as_ptr(), closes.len() as i64) }
    }
}
impl Drop for Plugin {
    fn drop(&mut self) {
        unsafe { dlclose(self.lib) };
    }
}

/// (name, path) of the plugins of a folder, sorted
fn list(dir: &str) -> Vec<(String, PathBuf)> {
    let mut found: Vec<_> = fs::read_dir(dir)
        .unwrap()
        .filter_map(|e| Some(e.ok()?.path()))
        .filter(|p| p.extension() == Some(OsStr::new("dylib")))
        .filter_map(|p| Some((p.file_stem()?.to_str()?.to_string(), p)))
        .filter(|(name, _)| !name.starts_with('.'))
        .collect();
    found.sort();
    found
}

static COPIES: AtomicU32 = AtomicU32::new(0);

/// Loads a private copy: a plugin that carries std is never unloaded, and dlopen on its path would answer with the old version.
fn load_copy(path: &Path) -> Result<Plugin, String> {
    let dir = std::env::var("OUT").unwrap_or_else(|_| ".".into());
    let n = COPIES.fetch_add(1, Relaxed); // a name never used before
    let copy = format!("{dir}/plugcopy/{}-{n}.dylib", std::process::id());
    fs::copy(path, &copy).map_err(|e| e.to_string())?;
    let plugin = Plugin::load(Path::new(&copy));
    let _ = fs::remove_file(&copy); // once mapped, the file needs no name
    plugin
}

type Stamp = (u64, i64, i64, u64);

fn watch(dir: &str) {
    let mut all: BTreeMap<String, (Stamp, Option<Plugin>)> = BTreeMap::new();
    let (mut last, mut first) = (String::new(), true);
    loop {
        let files = list(dir);
        all.retain(|name, _| {
            let keep = files.iter().any(|f| f.0 == *name);
            if !keep {
                println!("unload {name}");
            }
            keep
        });
        for (name, path) in files {
            let Ok(m) = fs::metadata(&path) else { continue };
            let stamp = (m.ino(), m.mtime(), m.mtime_nsec(), m.size());
            if all.get(&name).is_some_and(|p| p.0 == stamp) {
                continue;
            }
            all.remove(&name); // the old version is closed before the new one is opened
            let plugin = load_copy(&path);
            match &plugin {
                Ok(_) => println!("load {name}"),
                Err(why) => println!("loadfail {name} {why}"),
            }
            all.insert(name, (stamp, plugin.ok()));
        }
        let mut tick = String::from("tick");
        for (name, (_, plugin)) in &mut all {
            let Some(p) = plugin else { continue };
            match catch_unwind(|| p.call(&CLOSES)) {
                Ok(v) => tick += &format!(" {name}={v}"),
                Err(_) => {
                    println!("error {name} panicked");
                    *plugin = None;
                }
            }
        }
        if tick != last {
            println!("{tick}");
            last = tick;
        }
        if std::mem::take(&mut first) {
            println!("ready");
        }
        std::thread::sleep(Duration::from_millis(50));
    }
}

fn mark(label: &str) {
    println!("mark {label}");
    std::io::stdin().read_line(&mut String::new()).unwrap();
}

fn cycles(dir: &str) {
    let fleet = list(dir);
    let once = |path: &Path| Plugin::load(path).unwrap().call(&CLOSES);
    let mut sum: f64 = (0..10).map(|_| once(&fleet[0].1)).sum();
    mark("warm");
    sum += fleet.iter().map(|f| once(&f.1)).sum::<f64>();
    mark("c100");
    for _ in 0..9 {
        sum += fleet.iter().map(|f| once(&f.1)).sum::<f64>();
    }
    mark("c1000");
    println!("sum {sum}");
}

fn many(dir: &str) {
    let fleet = list(dir);
    mark("empty");
    let loaded: Vec<Plugin> = fleet.iter().map(|f| Plugin::load(&f.1).unwrap()).collect();
    let sum: f64 = loaded.iter().map(|p| p.call(&CLOSES)).sum();
    mark("loaded");
    println!("sum {sum}");
}

#[inline(never)]
extern "C-unwind" fn first_static(closes: *const f64, _count: i64) -> f64 {
    std::hint::black_box(());
    unsafe { *closes }
}

fn ns_per_call(f: impl Fn(&[f64]) -> f64) -> f64 {
    const N: u32 = 1_000_000;
    let (mut closes, mut sum) = (CLOSES, 0.0);
    let best = (0..5).map(|_| {
        let (start, mut calls) = (Instant::now(), 0.0);
        while start.elapsed() < Duration::from_millis(100) {
            for i in 0..N {
                closes[0] = f64::from(i);
                sum += f(&closes);
            }
            calls += f64::from(N);
        }
        start.elapsed().as_secs_f64() * 1e9 / calls
    });
    let best = best.fold(f64::MAX, f64::min);
    std::hint::black_box(sum);
    best
}

fn median_us(mut times: Vec<Duration>) -> f64 {
    times.sort();
    times[times.len() / 2].as_secs_f64() * 1e6
}

fn bench(dir: &str, first: &str) {
    let times = list(dir).into_iter().map(|f| {
        let start = Instant::now();
        let plugin = Plugin::load(&f.1).unwrap();
        std::hint::black_box(plugin.call(&CLOSES));
        start.elapsed() // before the plugin is dropped
    });
    println!("load_us {:.3}", median_us(times.collect()));
    let plugin = Plugin::load(Path::new(first)).unwrap();
    println!("static_ns {:.3}", ns_per_call(|c| first_static(c.as_ptr(), c.len() as i64)));
    println!("call_ns {:.3}", ns_per_call(|c| plugin.call(c)));
}

struct Worker {
    child: Child,
    input: ChildStdin,
    output: BufReader<ChildStdout>,
}
impl Worker {
    fn start(program: &str) -> Worker {
        let mut child = Command::new(program).stdin(Stdio::piped()).stdout(Stdio::piped()).spawn().unwrap();
        let (input, output) = (child.stdin.take().unwrap(), BufReader::new(child.stdout.take().unwrap()));
        Worker { child, input, output }
    }
    fn ask(&mut self) -> Option<f64> {
        let line = CLOSES.map(|c| c.to_string()).join(" ") + "\n";
        self.input.write_all(line.as_bytes()).ok()?;
        let mut answer = String::new();
        self.output.read_line(&mut answer).ok()?;
        answer.trim().parse().ok()
    }
}

fn process(good: &str, bad: &str) {
    let mut good = Worker::start(good);
    println!("value {}", good.ask().unwrap());
    let times = (0..2000).map(|_| {
        let start = Instant::now();
        good.ask().unwrap();
        start.elapsed()
    });
    println!("proc_us {:.3}", median_us(times.collect()));
    let mut bad = Worker::start(bad);
    if bad.ask().is_none() {
        println!("survived child ended by signal {}", bad.child.wait().unwrap().signal().unwrap_or(0));
    }
    println!("value {}", good.ask().unwrap());
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    match args.iter().map(String::as_str).collect::<Vec<_>>()[..] {
        ["watch", dir] => watch(dir),
        ["cycles", dir] => cycles(dir),
        ["many", dir] => many(dir),
        ["bench", dir, first] => bench(dir, first),
        ["proc", good, bad] => process(good, bad),
        _ => std::process::exit(2),
    }
}
