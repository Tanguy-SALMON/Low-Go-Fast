// Plugin host in Swift: dlopen, a @c function in the plugin. Contract and modes: ../SPEC.md
import Foundation

typealias Evaluate = @convention(c) (UnsafePointer<Double>, Int64) -> Double
struct Library { let handle: UnsafeMutableRawPointer, evaluate: Evaluate }
struct Failure: Error { let reason: String }
struct Stamp: Equatable { var inode: UInt64 = 0, size: Int64 = 0, seconds = 0, nanoseconds = 0 }

nonisolated(unsafe) let closes = UnsafeMutablePointer<Double>.allocate(capacity: 8)
closes.initialize(from: [100, 102, 101, 105, 107, 106, 110, 109], count: 8)
nonisolated(unsafe) var sum = 0.0

let copies = "\(ProcessInfo.processInfo.environment["OUT"] ?? ".")/plugcopy/\(getpid())"
nonisolated(unsafe) var copyCount = 0

// A private copy: a plugin that uses the standard library is never unloaded, and `cp` onto a file still mapped kills the host.
func load(_ path: String) throws(Failure) -> Library {
  func reason() -> String { String(cString: dlerror()).replacingOccurrences(of: "\n", with: " ") }
  copyCount += 1
  let copy = "\(copies)-\(copyCount).dylib"
  guard copyfile(path, copy, nil, copyfile_flags_t(COPYFILE_DATA)) == 0 else { throw Failure(reason: String(cString: strerror(errno))) }
  defer { unlink(copy) } // once mapped, the file needs no name
  guard let handle = dlopen(copy, RTLD_NOW | RTLD_LOCAL) else { throw Failure(reason: reason()) }
  guard let symbol = dlsym(handle, "evaluate") else { let why = reason(); dlclose(handle); throw Failure(reason: why) }
  return Library(handle: handle, evaluate: unsafeBitCast(symbol, to: Evaluate.self))
}

func pluginFiles(_ folder: String) -> [String] {
  ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).filter { !$0.hasPrefix(".") && $0.hasSuffix(".dylib") }.sorted()
}

func watch(_ folder: String) -> Never {
  var plugins: [String: (stamp: Stamp, library: Library?)] = [:], last: String?, first = true
  while true {
    autoreleasepool {
      var seen = Set<String>()
      for file in pluginFiles(folder) {
        var st = stat()
        guard stat("\(folder)/\(file)", &st) == 0 else { continue }
        let name = String(file.dropLast(6)), stamp = Stamp(inode: st.st_ino, size: st.st_size, seconds: st.st_mtimespec.tv_sec, nanoseconds: st.st_mtimespec.tv_nsec)
        seen.insert(name)
        if plugins[name]?.stamp == stamp { continue }
        if let old = plugins[name]?.library { dlclose(old.handle) }
        do throws(Failure) { plugins[name] = (stamp, try load("\(folder)/\(file)")); print("load \(name)") }
        catch { plugins[name] = (stamp, nil); print("loadfail \(name) \(error.reason)") }
      }
      for name in plugins.keys.filter({ !seen.contains($0) }).sorted() {
        if let old = plugins.removeValue(forKey: name)?.library { dlclose(old.handle) }
        print("unload \(name)")
      }
      let line = plugins.sorted { $0.key < $1.key }.reduce("tick") { line, plugin in
        plugin.value.library.map { "\(line) \(plugin.key)=\($0.evaluate(closes, 8))" } ?? line
      }
      if line != last { print(line); last = line }
      if first { print("ready"); first = false }
    }
    usleep(50_000)
  }
}

func fleet(_ folder: String) -> [String] { pluginFiles(folder).map { "\(folder)/\($0)" } }
func mark(_ label: String) { print("mark \(label)"); if readLine() == nil { exit(1) } }
func once(_ path: String) throws { let library = try load(path); sum += library.evaluate(closes, 8); dlclose(library.handle) }
func now() -> Double { Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) }
func median(_ times: [Double]) -> Double { times.sorted()[times.count / 2] }
func fixed(_ value: Double, _ digits: Int) -> String { String(format: "%.\(digits)f", value) }

@c @inline(never) func firstStatic(_ closes: UnsafePointer<Double>, _ count: Int64) -> Double { closes[0] }
// inlined, so that the static call below stays a direct call
@inline(__always) func perCall(_ call: () -> Double) -> Double {
  (0..<5).map { _ in
    var calls = 0.0, total = 0.0, elapsed = 0.0
    let start = now()
    repeat {
      for i in 0..<1_000_000 { closes[0] = Double(i); total += call() }
      calls += 1_000_000; elapsed = now() - start
    } while elapsed < 1e8
    sum += total
    return elapsed / calls
  }.min()!
}

struct Child {
  let process = Process(), input = Pipe(), output: UnsafeMutablePointer<FILE>
  init(_ path: String) throws {
    let out = Pipe()
    process.executableURL = URL(fileURLWithPath: path)
    process.standardInput = input; process.standardOutput = out
    try process.run()
    output = fdopen(dup(out.fileHandleForReading.fileDescriptor), "r")
  }
  func ask() -> Double? {
    let line = (0..<8).map { "\(closes[$0])" }.joined(separator: " ") + "\n"
    guard (try? input.fileHandleForWriting.write(contentsOf: Data(line.utf8))) != nil else { return nil }
    var answer = [CChar](repeating: 0, count: 256)
    return fgets(&answer, 256, output) == nil ? nil : strtod(answer, nil)
  }
}

setvbuf(stdout, nil, _IOLBF, 0)
let arguments = CommandLine.arguments
guard arguments.count > 2 else { exit(2) }
switch arguments[1] {
case "watch": watch(arguments[2])
case "cycles":
  let files = fleet(arguments[2])
  for _ in 0..<10 { try once(files[0]) }
  mark("warm"); try files.forEach(once)
  mark("c100"); for _ in 0..<9 { try files.forEach(once) }
  mark("c1000"); print("sum \(fixed(sum, 6))")
case "many":
  let files = fleet(arguments[2])
  mark("empty"); for file in files { sum += try load(file).evaluate(closes, 8) }
  mark("loaded"); print("sum \(fixed(sum, 6))")
case "bench" where arguments.count > 3:
  let times = try fleet(arguments[2]).map { path in
    let start = now(), library = try load(path)
    sum += library.evaluate(closes, 8)
    let elapsed = now() - start
    dlclose(library.handle)
    return elapsed
  }
  print("load_us \(fixed(median(times) / 1000, 3))")
  let evaluate = try load(arguments[3]).evaluate
  print("static_ns \(fixed(perCall { firstStatic(closes, 8) }, 3))")
  print("call_ns \(fixed(perCall { evaluate(closes, 8) }, 3))")
case "proc" where arguments.count > 3:
  signal(SIGPIPE, SIG_IGN)
  let good = try Child(arguments[2])
  guard let value = good.ask() else { exit(1) }
  print("value \(value)")
  print("proc_us \(fixed(median((0..<2000).map { _ in let start = now(); _ = good.ask(); return now() - start }) / 1000, 3))")
  let bad = try Child(arguments[3])
  if bad.ask() == nil { bad.process.waitUntilExit(); print("survived child ended by signal \(bad.process.terminationStatus)") }
  if let value = good.ask() { print("value \(value)") }
default: exit(2)
}
