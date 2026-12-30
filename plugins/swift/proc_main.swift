// stand-alone form of a plugin: one line of closes in, one value out
import Darwin
@main struct Program {
  static func main() {
    setvbuf(stdout, nil, _IOLBF, 0)
    while let line = readLine() {
      let closes = line.split(separator: " ").compactMap { Double($0) }
      print(evaluate(closes, Int64(closes.count)))
    }
  }
}
