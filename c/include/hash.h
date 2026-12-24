/* FNV-1a 64 (SPEC section 8.3). */
#ifndef LANGBENCH_HASH_H
#define LANGBENCH_HASH_H

#include <stdint.h>

#define FNV_OFFSET UINT64_C(0xcbf29ce484222325)
#define FNV_PRIME UINT64_C(0x100000001b3)

/* Feeds one byte. */
static inline uint64_t fnv_byte(uint64_t hash, uint8_t byte) { return (hash ^ byte) * FNV_PRIME; }

/* Feeds the 8 bytes of `value`, least significant first. */
static inline uint64_t fnv_u64(uint64_t hash, uint64_t value) {
    for (unsigned shift = 0; shift < 64; shift += 8) {
        hash = fnv_byte(hash, (uint8_t)(value >> shift));
    }
    return hash;
}

#endif
