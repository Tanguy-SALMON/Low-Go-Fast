module backtest

// FNV-1a 64-bit offset basis: the hash of nothing.
const fnv_offset = u64(0xcbf29ce484222325)

// FNV-1a 64-bit prime.
const fnv_prime = u64(0x100000001b3)

// fnv_u8 feeds one byte to the running hash (unsigned multiplication wraps modulo 2^64).
@[ignore_overflow; inline]
fn fnv_u8(hash u64, value u8) u64 {
	return (hash ^ u64(value)) * fnv_prime
}

// fnv_u64 feeds the 8 bytes of `value`, least significant first.
@[inline]
fn fnv_u64(hash u64, value u64) u64 {
	mut h := hash
	for shift := 0; shift < 64; shift += 8 {
		h = fnv_u8(h, u8((value >> shift) & 0xff))
	}
	return h
}
