//// Stand-alone form of a plugin: one line of closes in, one value out.

import plugin

type Input

@external(erlang, "io", "get_line")
fn get_line(prompt: String) -> Input

/// A line, or the atom eof.
@external(erlang, "erlang", "is_binary")
fn is_line(input: Input) -> Bool

@external(erlang, "string", "lexemes")
fn split(line: Input, separators: List(Int)) -> List(String)

@external(erlang, "erlang", "binary_to_float")
fn to_float(number: String) -> Float

@external(erlang, "lists", "map")
fn map(function: fn(a) -> b, list: List(a)) -> List(b)

@external(erlang, "io", "format")
fn print(format: String, values: List(Float)) -> anything

pub fn main() -> Nil {
  let line = get_line("")
  case is_line(line) {
    True -> {
      print("~w~n", [plugin.evaluate(map(to_float, split(line, [32, 10])))])
      main()
    }
    False -> Nil
  }
}
