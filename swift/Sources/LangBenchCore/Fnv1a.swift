/// Streaming 64-bit FNV-1a hash.
struct Fnv1a: Equatable {
    private(set) var value: UInt64 = 0xcbf2_9ce4_8422_2325

    /// Feeds one byte.
    mutating func combine(_ byte: UInt8) {
        value = (value ^ UInt64(byte)) &* 0x100_0000_01b3
    }

    /// Feeds the 8 bytes of a word, least significant first.
    mutating func combine(littleEndian word: UInt64) {
        for shift in stride(from: 0, to: 64, by: 8) {
            combine(UInt8(truncatingIfNeeded: word >> UInt64(shift)))
        }
    }
}
