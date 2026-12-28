package langbench

// FNV-1a 64 (SPEC 8.3).
FNV_OFFSET :: u64(0xcbf29ce484222325)
FNV_PRIME :: u64(0x100000001b3)

fnv_byte :: #force_inline proc(h: u64, x: u8) -> u64 {
	return (h ~ u64(x)) * FNV_PRIME
}

// Feeds v as 8 bytes, little-endian.
fnv_u64 :: proc(h: u64, v: u64) -> u64 {
	h := h
	for i in uint(0) ..< 8 {
		h = fnv_byte(h, u8(v >> (8 * i)))
	}
	return h
}
