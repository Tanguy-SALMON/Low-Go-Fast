//// The plugin `first`, compiled in the host. In its own module because Gleam asks the Erlang compiler to inline inside a module.

pub fn evaluate(closes: List(Float)) -> Float {
  let assert [first, ..] = closes
  first
}
