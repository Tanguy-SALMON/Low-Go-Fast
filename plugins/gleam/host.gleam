//// Plugin host in Gleam: compiled modules (.beam) given to the code server of the Erlang VM. Contract and modes: ../SPEC.md

import host_static

const closes = [100.0, 102.0, 101.0, 105.0, 107.0, 106.0, 110.0, 109.0]

type Evaluate =
  fn(List(Float)) -> Float

pub fn main() -> Nil {
  // the first argument of an escript is its own name
  let assert [_, ..arguments] = map(to_string, arguments())
  case arguments {
    ["watch", folder] -> watch(folder, [], "")
    ["cycles", folder] -> cycles(fleet(folder))
    ["many", folder] -> many(fleet(folder))
    ["bench", folder, first] -> bench(fleet(folder), file(first))
    ["proc", good, bad] -> proc(good, bad)
    _ -> panic as "usage: host watch|cycles|many|bench|proc ..."
  }
}

// Loading. The compiler cannot check a module that arrives later: the type of evaluate is a promise of the plugin's author.

@external(erlang, "host_ffi", "load")
fn load(name: String, path: String) -> Result(Evaluate, String)

@external(erlang, "host_ffi", "attempt")
fn attempt(function: fn() -> a) -> Result(a, String)

@external(erlang, "code", "delete")
fn delete(module: Atom) -> Bool

@external(erlang, "code", "purge")
fn purge(module: Atom) -> Bool

/// The VM keeps the current and the old code of a module: delete makes it old, purge frees it.
fn unload(name: String) -> Nil {
  let module = to_atom("plugin@" <> name)
  delete(module)
  purge(module)
  Nil
}

// Files

type File {
  File(name: String, path: String, signature: Signature)
}

type Signature {
  Missing
  Signature(inode: Int, modified: Int, size: Int)
}

type FileInfo

/// Fields of Erlang's file_info record: 2 is the size, 6 the modification time, 12 the inode.
@external(erlang, "erlang", "element")
fn element(position: Int, info: FileInfo) -> Int

type InfoOption {
  Time(TimeFormat)
}

type TimeFormat {
  Posix
}

fn file(path: String) -> File {
  // shortcut: Erlang gives whole seconds, so a cp of the same size within the same second is missed; hash the file if that matters
  let signature = case read_file_info(path, [Time(Posix)]) {
    Ok(info) -> Signature(element(12, info), element(6, info), element(2, info))
    Error(_) -> Missing
  }
  File(basename(path, ".beam"), path, signature)
}

fn fleet(folder: String) -> List(File) {
  let assert Ok(names) = list_dir(folder)
  map(to_string, names)
  |> keep(fn(name) {
    case name {
      "." <> _ -> False
      _ -> extension(name) == ".beam"
    }
  })
  |> sort
  |> map(fn(name) { file(folder <> "/" <> name) }, _)
  |> keep(fn(file) { file.signature != Missing })
}

// watch

type Plugin {
  Plugin(file: File, state: State)
}

type State {
  Active(Evaluate)
  Broken
}

fn watch(folder: String, plugins: List(Plugin), last: String) -> Nil {
  let files = fleet(folder)
  each(plugins, fn(plugin) {
    case any(fn(file: File) { file.name == plugin.file.name }, files) {
      True -> Nil
      False -> {
        unload(plugin.file.name)
        print("unload " <> plugin.file.name)
      }
    }
  })
  let called = map(fn(file) { call(refresh(file, plugins)) }, files)
  let line =
    fold(
      fn(result: #(Plugin, String), line) { line <> result.1 },
      "tick",
      called,
    )
  case line == last {
    True -> Nil
    False -> print(line)
  }
  case last {
    "" -> print("ready")
    _ -> Nil
  }
  sleep(50)
  watch(folder, map(fn(result: #(Plugin, String)) { result.0 }, called), line)
}

/// The plugin as it is when its file did not change, loaded again otherwise.
fn refresh(file: File, plugins: List(Plugin)) -> Plugin {
  case plugins {
    [plugin, ..] if plugin.file == file -> plugin
    [_, ..rest] -> refresh(file, rest)
    [] -> {
      unload(file.name)
      case load(file.name, file.path) {
        Ok(evaluate) -> {
          print("load " <> file.name)
          Plugin(file, Active(evaluate))
        }
        Error(reason) -> {
          print("loadfail " <> file.name <> " " <> reason)
          Plugin(file, Broken)
        }
      }
    }
  }
}

fn call(plugin: Plugin) -> #(Plugin, String) {
  case plugin.state {
    Broken -> #(plugin, "")
    Active(evaluate) -> {
      let name = plugin.file.name
      let result =
        attempt(fn() {
          let value = evaluate(closes)
          assert is_float(value) as "evaluate did not return a Float"
          value
        })
      case result {
        Ok(value) -> #(plugin, " " <> name <> "=" <> decimal(value))
        Error(reason) -> {
          print("error " <> name <> " " <> reason)
          unload(name)
          #(Plugin(..plugin, state: Broken), "")
        }
      }
    }
  }
}

// cycles, many

fn load_and_call(file: File) -> Float {
  let assert Ok(evaluate) = load(file.name, file.path)
  evaluate(closes)
}

fn once(file: File, sum: Float) -> Float {
  let value = load_and_call(file)
  unload(file.name)
  sum +. value
}

fn cycles(files: List(File)) -> Nil {
  let assert [first, ..] = files
  let sum = repeat(10, 0.0, fn(sum) { once(first, sum) })
  mark("warm")
  let sum = fold(once, sum, files)
  mark("c100")
  let sum = repeat(9, sum, fn(sum) { fold(once, sum, files) })
  mark("c1000")
  print("sum " <> decimal(sum))
}

fn many(files: List(File)) -> Nil {
  mark("empty")
  let sum = fold(fn(file, sum) { sum +. load_and_call(file) }, 0.0, files)
  mark("loaded")
  print("sum " <> decimal(sum))
}

/// Collected first: a checkpoint measures what is still referenced, not what each process has not cleaned yet.
fn mark(label: String) -> Nil {
  each(processes(), garbage_collect)
  print("mark " <> label)
  assert is_line(get_line("")) as "standard input closed"
  Nil
}

// bench

fn bench(files: List(File), first: File) -> Nil {
  let times =
    map(
      fn(file: File) {
        let start = now(Nanosecond)
        load_and_call(file)
        let time = now(Nanosecond) - start
        unload(file.name)
        time
      },
      files,
    )
  print("load_us " <> decimal(median(times)))
  let assert [_, ..rest] = closes
  print("static_ns " <> decimal(best(fn(n) { static_loop(n, rest, 0.0) })))
  let assert Ok(evaluate) = load(first.name, first.path)
  print(
    "call_ns " <> decimal(best(fn(n) { plugin_loop(n, evaluate, rest, 0.0) })),
  )
}

fn static_loop(n: Int, rest: List(Float), sum: Float) -> Float {
  case n {
    0 -> sum
    _ ->
      static_loop(
        n - 1,
        rest,
        sum +. host_static.evaluate([to_float(n), ..rest]),
      )
  }
}

fn plugin_loop(
  n: Int,
  evaluate: Evaluate,
  rest: List(Float),
  sum: Float,
) -> Float {
  case n {
    0 -> sum
    _ ->
      plugin_loop(n - 1, evaluate, rest, sum +. evaluate([to_float(n), ..rest]))
  }
}

/// Nanoseconds per call, best of 5 loops of at least 100 ms.
fn best(loop: fn(Int) -> Float) -> Float {
  repeat(5, 1.0e18, fn(best) {
    let time = per_call(loop, now(Nanosecond), 1_000_000)
    case time <. best {
      True -> time
      False -> best
    }
  })
}

fn per_call(loop: fn(Int) -> Float, start: Int, calls: Int) -> Float {
  loop(1_000_000)
  let time = now(Nanosecond) - start
  case time < 100_000_000 {
    True -> per_call(loop, start, calls + 1_000_000)
    False -> to_float(time) /. to_float(calls)
  }
}

/// In microseconds, from nanoseconds.
fn median(times: List(Int)) -> Float {
  to_float(nth(length(times) / 2 + 1, sort(times))) /. 1000.0
}

// proc: a port is a child process owned by the VM

type Port

type Program {
  SpawnExecutable(String)
}

type PortOption {
  Binary
  ExitStatus
  Line(Int)
}

@external(erlang, "erlang", "open_port")
fn open_port(program: Program, options: List(PortOption)) -> Port

@external(erlang, "erlang", "port_command")
fn port_command(port: Port, text: String) -> Bool

@external(erlang, "host_ffi", "receive_line")
fn receive_line(port: Port) -> Result(String, Int)

fn proc(good: String, bad: String) -> Nil {
  let good = start(good)
  print_answer(good)
  let times =
    map(
      fn(_) {
        let start = now(Nanosecond)
        let assert Ok(_) = ask(good)
        now(Nanosecond) - start
      },
      sequence(1, 2000),
    )
  print("proc_us " <> decimal(median(times)))
  let assert Error(status) = ask(start(bad))
  print("survived child ended with status " <> int_to_string(status))
  print_answer(good)
}

fn start(program: String) -> Port {
  open_port(SpawnExecutable(program), [Binary, ExitStatus, Line(4096)])
}

fn ask(port: Port) -> Result(String, Int) {
  let line = fold(fn(close, line) { line <> decimal(close) <> " " }, "", closes)
  port_command(port, line <> "\n")
  receive_line(port)
}

fn print_answer(port: Port) -> Nil {
  let assert Ok(value) = ask(port)
  print("value " <> value)
}

// Erlang's own library, typed. A real project would take gleam_stdlib and gleam_erlang for these.

type Atom

type Charlist

type Pid

type Input

type Unit {
  Nanosecond
}

type FloatFormat {
  Short
}

@external(erlang, "erlang", "binary_to_atom")
fn to_atom(text: String) -> Atom

@external(erlang, "init", "get_plain_arguments")
fn arguments() -> List(Charlist)

@external(erlang, "unicode", "characters_to_binary")
fn to_string(text: Charlist) -> String

@external(erlang, "erlang", "integer_to_binary")
fn int_to_string(value: Int) -> String

@external(erlang, "erlang", "float_to_binary")
fn float_to_binary(value: Float, options: List(FloatFormat)) -> String

fn decimal(value: Float) -> String {
  float_to_binary(value, [Short])
}

@external(erlang, "erlang", "float")
fn to_float(value: Int) -> Float

@external(erlang, "erlang", "is_float")
fn is_float(value: Float) -> Bool

@external(erlang, "file", "list_dir")
fn list_dir(folder: String) -> Result(List(Charlist), Atom)

@external(erlang, "file", "read_file_info")
fn read_file_info(
  path: String,
  options: List(InfoOption),
) -> Result(FileInfo, Atom)

@external(erlang, "filename", "extension")
fn extension(path: String) -> String

@external(erlang, "filename", "basename")
fn basename(path: String, extension: String) -> String

@external(erlang, "lists", "map")
fn map(function: fn(a) -> b, list: List(a)) -> List(b)

@external(erlang, "lists", "filter")
fn filter(function: fn(a) -> Bool, list: List(a)) -> List(a)

fn keep(list: List(a), function: fn(a) -> Bool) -> List(a) {
  filter(function, list)
}

@external(erlang, "lists", "any")
fn any(function: fn(a) -> Bool, list: List(a)) -> Bool

@external(erlang, "lists", "foldl")
fn fold(function: fn(a, b) -> b, start: b, list: List(a)) -> b

fn each(list: List(a), function: fn(a) -> b) -> Nil {
  case list {
    [] -> Nil
    [first, ..rest] -> {
      function(first)
      each(rest, function)
    }
  }
}

fn repeat(times: Int, value: a, function: fn(a) -> a) -> a {
  case times {
    0 -> value
    _ -> repeat(times - 1, function(value), function)
  }
}

@external(erlang, "lists", "sort")
fn sort(list: List(a)) -> List(a)

@external(erlang, "lists", "nth")
fn nth(position: Int, list: List(a)) -> a

@external(erlang, "lists", "seq")
fn sequence(from: Int, to: Int) -> List(Int)

@external(erlang, "erlang", "length")
fn length(list: List(a)) -> Int

@external(erlang, "erlang", "monotonic_time")
fn now(unit: Unit) -> Int

@external(erlang, "timer", "sleep")
fn sleep(milliseconds: Int) -> Atom

@external(erlang, "erlang", "processes")
fn processes() -> List(Pid)

@external(erlang, "erlang", "garbage_collect")
fn garbage_collect(process: Pid) -> Bool

@external(erlang, "io", "get_line")
fn get_line(prompt: String) -> Input

/// A line, or the atom eof.
@external(erlang, "erlang", "is_binary")
fn is_line(input: Input) -> Bool

@external(erlang, "io", "put_chars")
fn put_chars(text: String) -> Atom

fn print(line: String) -> Nil {
  put_chars(line <> "\n")
  Nil
}
