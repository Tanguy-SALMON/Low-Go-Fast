//! FNV-1a 64-bit hash (SPEC 8.3).

const OFFSET_BASIS: u64 = 0xcbf2_9ce4_8422_2325;
const PRIME: u64 = 0x0100_0000_01b3;

/// Running FNV-1a hash.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Fnv1a(u64);

impl Fnv1a {
    /// A hash that has seen no byte yet.
    pub const fn new() -> Self {
        Self(OFFSET_BASIS)
    }

    /// Feeds one byte.
    pub fn write_u8(&mut self, byte: u8) {
        self.0 = (self.0 ^ u64::from(byte)).wrapping_mul(PRIME);
    }

    /// Feeds the 8 bytes of `value`, least significant first.
    pub fn write_u64(&mut self, value: u64) {
        for byte in value.to_le_bytes() {
            self.write_u8(byte);
        }
    }

    /// The hash of the bytes fed so far.
    pub const fn finish(self) -> u64 {
        self.0
    }
}

impl Default for Fnv1a {
    fn default() -> Self {
        Self::new()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reference_values() {
        let mut hash = Fnv1a::new();
        assert_eq!(hash.finish(), 0xcbf2_9ce4_8422_2325);
        hash.write_u8(b'a');
        assert_eq!(hash.finish(), 0xaf63_dc4c_8601_ec8c);
    }

    #[test]
    fn integers_are_little_endian() {
        let mut whole = Fnv1a::new();
        whole.write_u64(0x0102);
        let mut bytes = Fnv1a::new();
        for byte in [2, 1, 0, 0, 0, 0, 0, 0] {
            bytes.write_u8(byte);
        }
        assert_eq!(whole, bytes);
    }
}
