///|
/// Stand-alone form of a plugin: one line of closes in, one value out.
async fn main {
  while @stdio.stdin.read_until(b"\n") is Some(line) {
    let closes = [
      for word in @utf8.decode(line).split(" ") if !word.is_empty() => {
        @string.parse_double(word)
      }
    ]
    @stdio.stdout.write(
      @utf8.encode("\{@plugin.evaluate(FixedArray::from_array(closes))}\n"),
    )
  }
}
