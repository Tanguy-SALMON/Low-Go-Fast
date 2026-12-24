/// FNV-1a hashing and number formatting (SPEC.md sections 8.3 and 8.4).

@import Foundation;

NS_ASSUME_NONNULL_BEGIN

/// Starting value of an FNV-1a 64 hash.
static const uint64_t LBHashOffset = 0xcbf29ce484222325ULL;

/// Feeds one byte to an FNV-1a 64 hash.
uint64_t LBHashByte(uint64_t hash, uint8_t byte);

/// Feeds the 8 bytes of a value, least significant first.
uint64_t LBHashUInt64(uint64_t hash, uint64_t value);

/// The 64 bits of an f64.
uint64_t LBDoubleBits(double value);

/// The exact binary value rounded once to 6 decimals, ties to even; `-` whenever the sign bit is set.
NSString *LBFormatFixed6(double value);

/// 16 lowercase hexadecimal digits, zero-padded.
NSString *LBFormatHex64(uint64_t value);

NS_ASSUME_NONNULL_END
