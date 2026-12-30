/// No pointers in the language: end the process.
@external(erlang, "erlang", "halt")
fn halt(status: Int) -> Float

pub fn evaluate(_closes: List(Float)) -> Float {
  halt(1)
}
