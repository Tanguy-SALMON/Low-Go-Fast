#import "LBFormat.h"

static const uint64_t LBHashPrime = 0x100000001b3ULL;

uint64_t LBHashByte(uint64_t hash, uint8_t byte) { return (hash ^ byte) * LBHashPrime; }

uint64_t LBHashUInt64(uint64_t hash, uint64_t value) {
    for (int shift = 0; shift < 64; shift += 8) {
        hash = LBHashByte(hash, (uint8_t)(value >> shift));
    }
    return hash;
}

uint64_t LBDoubleBits(double value) {
    uint64_t bits;
    memcpy(&bits, &value, sizeof bits);
    return bits;
}

NSString *LBFormatFixed6(double value) {
    // Foundation formats without a locale here, and the system's conversion is exact (round half to even on
    // the binary value); the test vectors of the specification check it.
    return [NSString stringWithFormat:@"%.6f", value];
}

NSString *LBFormatHex64(uint64_t value) { return [NSString stringWithFormat:@"%016llx", value]; }
