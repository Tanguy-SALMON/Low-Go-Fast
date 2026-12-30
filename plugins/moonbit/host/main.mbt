///|
/// Plugin host in MoonBit. Contract and modes: ../../SPEC.md
let closes : FixedArray[Double] = [100, 102, 101, 105, 107, 106, 110, 109]

///|
const EXT : String = ".dylib"

///|
async fn say(line : String) -> Unit {
  @stdio.stdout.write(@utf8.encode(line + "\n"))
}

///|
/// Names of the plugins of a folder, sorted, without extension.
async fn plugins_of(folder : String) -> Array[String] {
  let names = [
    for file in @fs.readdir(folder) if file is [.. name, .. EXT] => {
      name.to_owned()
    }
  ]
  names.sort_by((a, b) => a[:].lexical_compare(b)) // the natural order of strings puts the shorter first
  names
}

///|
priv struct Seen {
  stamp : (@fs.Timestamp, @fs.Timestamp, Int64)
  plugin : Plugin?
}

///|
async fn watch(folder : String) -> Unit {
  let all : Map[String, Seen] = Map([])
  let mut last = ""
  for first = true;; first = false {
    let names = plugins_of(folder)
    for name in names {
      let path = "\{folder}/\{name}\{EXT}"
      // the standard library does not give the inode; a rename changes ctime
      let stamp = (@fs.mtime(path), @fs.ctime(path), @fs.file_size(path)) catch {
        _ => continue // gone since the listing
      }
      if all.get(name) is Some(old) {
        if old.stamp == stamp {
          continue
        }
        if old.plugin is Some(plugin) {
          plugin.unload()
        }
      }
      let plugin = try Plugin::load(path) catch {
        LoadError(reason) => {
          say("loadfail \{name} \{reason.replace_all(old="\n", new=" ")}")
          None
        }
      } noraise {
        plugin => {
          say("load \{name}")
          Some(plugin)
        }
      }
      all[name] = { stamp, plugin }
    }
    for name in all.keys().collect() {
      if !names.contains(name) {
        if all[name].plugin is Some(plugin) {
          plugin.unload()
        }
        all.remove(name)
        say("unload \{name}")
      }
    }
    let line = StringBuilder()
    line.write_string("tick")
    for name in names {
      if all.get(name) is Some({ plugin: Some(plugin), .. }) {
        line.write_string(" \{name}=\{(plugin.evaluate)(closes)}")
      }
    }
    if line.to_string() != last {
      last = line.to_string()
      say(last)
    }
    if first {
      say("ready")
    }
    @async.sleep(50)
  }
}

///|
async fn mark(label : String) -> Unit {
  say("mark \{label}")
  ignore(@stdio.stdin.read_until(b"\n"))
}

///|
fn once(path : String) -> Double raise {
  let plugin = Plugin::load(path)
  let value = (plugin.evaluate)(closes)
  plugin.unload()
  value
}

///|
async fn fleet(folder : String) -> Array[String] {
  plugins_of(folder).map(name => "\{folder}/\{name}\{EXT}")
}

///|
async fn cycles(folder : String) -> Unit {
  let files = fleet(folder)
  let mut sum = 0.0
  for _ in 0..<10 {
    sum += once(files[0])
  }
  mark("warm")
  for file in files {
    sum += once(file)
  }
  mark("c100")
  for _ in 0..<9 {
    for file in files {
      sum += once(file)
    }
  }
  mark("c1000")
  say("sum \{sum}")
}

///|
async fn many(folder : String) -> Unit {
  let files = fleet(folder)
  mark("empty")
  let kept = files.map(file => Plugin::load(file))
  let mut sum = 0.0
  for plugin in kept {
    sum += (plugin.evaluate)(closes)
  }
  mark("loaded")
  say("sum \{sum}")
}

///|
/// Microseconds since `start`.
fn since(start : @bench.Timestamp) -> Double {
  @bench.monotonic_clock_end(start)
}

///|
fn median(times : Array[Double]) -> Double {
  times.sort()
  times[times.length() / 2]
}

///|
#inline(never)
fn first_static(closes : FixedArray[Double]) -> Double {
  closes[0]
}

///|
let sink : Ref[Double] = { val: 0 }

///|
/// Nanoseconds per call of a plugin, or of `first_static` without one: best of 5 loops of at least 100 ms.
fn per_call(plugin : Plugin?) -> Double {
  let mut best = @double.infinity
  for _ in 0..<5 {
    let start = @bench.monotonic_clock_start()
    let mut calls = 0.0
    let mut sum = 0.0
    while since(start) < 100_000 {
      for i in 0..<1_000_000 {
        closes[0] = i.to_double()
        sum += match plugin {
          Some({ evaluate, .. }) => evaluate(closes)
          None => first_static(closes)
        }
      }
      calls += 1_000_000
    }
    best = @cmp.minimum(best, since(start) * 1000 / calls)
    sink.val += sum
  }
  best
}

///|
async fn bench(folder : String, first : String) -> Unit {
  let times = fleet(folder).map(file => {
    let start = @bench.monotonic_clock_start()
    let plugin = Plugin::load(file)
    sink.val += (plugin.evaluate)(closes)
    let time = since(start)
    plugin.unload()
    time
  })
  say("load_us \{median(times)}")
  let plugin = Plugin::load(first)
  say("static_ns \{per_call(None)}")
  say("call_ns \{per_call(Some(plugin))}")
}

///|
async fn ask(child : @process.Process) -> Double {
  child.stdin.write(@utf8.encode(closes.iter().map(close => close.to_string()).join(" ") + "\n"))
  guard child.stdout.read_until(b"\n") is Some(line) else { fail("no answer") }
  @string.parse_double(@utf8.decode(line))
}

///|
async fn proc(good : String, bad : String) -> Unit {
  @async.with_task_group(group => {
    let start = program => {
      @process.spawn(group, program, [], stdin=FeedFromParent, stdout=Collect, no_wait=true, accepted_exit_code=_ => true)
    }
    let child = start(good)
    say("value \{ask(child)}")
    let times = []
    for _ in 0..<2000 {
      let start = @bench.monotonic_clock_start()
      ignore(ask(child))
      times.push(since(start))
    }
    say("proc_us \{median(times)}")
    let faulty = start(bad)
    try ask(faulty) catch {
      error => say("survived child ended with status \{faulty.wait()} (\{error})")
    } noraise {
      value => say("no fault, value \{value}")
    }
    say("value \{ask(child)}")
  })
}

///|
async fn main {
  match @env.args()[1:] {
    ["watch", folder] => watch(folder)
    ["cycles", folder] => cycles(folder)
    ["many", folder] => many(folder)
    ["bench", folder, first] => bench(folder, first)
    ["proc", good, bad] => proc(good, bad)
    _ => @env.exit(2)
  }
}
