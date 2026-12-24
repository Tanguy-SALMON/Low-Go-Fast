module main

const fnv_offset = u64(0xcbf29ce484222325)
const fnv_prime = u64(0x100000001b3)

// fnv_byte feeds one byte to an FNV-1a 64 hash (multiplication wraps modulo 2^64).
fn fnv_byte(hash u64, value u8) u64 {
	return (hash ^ u64(value)) * fnv_prime
}

// fnv_u64 feeds the 8 bytes of `value`, little-endian.
fn fnv_u64(hash u64, value u64) u64 {
	mut h := hash
	mut rest := value
	for _ in 0 .. 8 {
		h = fnv_byte(h, u8(rest & 0xff))
		rest >>= 8
	}
	return h
}
