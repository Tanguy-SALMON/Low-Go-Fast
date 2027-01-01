//! FNV-1a 64-bit hashing of little-endian integers.

/// Hash of no input at all.
pub const OFFSET: u64 = 0xcbf29ce484222325
const PRIME: u64 = 0x100000001b3

/// Feeds one byte.
@inline
pub fn add_byte(hash: u64, byte: u64) -> u64 {
    (hash ^ byte).wrapping_mul(PRIME)
}

/// Feeds `value` as 8 bytes, least significant first.
pub fn add_u64(hash: u64, value: u64) -> u64 {
    var h = hash
    var rest = value
    for _i in 0..8 {
        h = add_byte(h, rest & 0xFF)
        rest = rest >> 8
    }
    h
}

test "fnv-1a reference vectors" {
    assert OFFSET == 14695981039346656037
    assert add_byte(OFFSET, 97) == 0xaf63dc4c8601ec8c
    // "foobar" as the low bytes of an integer, then its two zero bytes.
    let foobar = add_u64(OFFSET, 0x7261626f6f66)
    assert foobar == add_byte(add_byte(0x85944171f73967e8, 0), 0)
}
