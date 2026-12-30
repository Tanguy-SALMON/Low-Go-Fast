//// Fixed-size, read-only arrays backed by Erlang tuples (O(1) indexed reads).

/// An immutable array of `a`, stored as an Erlang tuple.
pub type Array(a)

/// Builds an array from a list, keeping the order.
@external(erlang, "erlang", "list_to_tuple")
pub fn from_list(items: List(a)) -> Array(a)

/// Number of elements.
@external(erlang, "erlang", "tuple_size")
pub fn size(array: Array(a)) -> Int

@external(erlang, "erlang", "element")
fn element(position: Int, array: Array(a)) -> a

/// Reads the element at the 0-based `index` (crashes when out of range).
pub fn get(array: Array(a), index: Int) -> a {
  element(index + 1, array)
}
