package backtest

// FNV-1a 64-bit parameters.
const (
	fnvOffset Hash = 0xcbf29ce484222325
	fnvPrime  Hash = 0x100000001b3
)

// Hash is the running state of an FNV-1a 64-bit hash (SPEC section 8.3).
type Hash uint64

// addByte returns the hash after feeding one byte.
func (h Hash) addByte(b byte) Hash {
	return (h ^ Hash(b)) * fnvPrime
}

// addUint64 returns the hash after feeding v as 8 little-endian bytes.
func (h Hash) addUint64(v uint64) Hash {
	for shift := 0; shift < 64; shift += 8 {
		h = h.addByte(byte(v >> shift))
	}
	return h
}
