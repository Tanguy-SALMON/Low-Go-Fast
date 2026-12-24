import Testing

@testable import LangBenchCore

@Suite struct FormattingTests {
    @Test(arguments: [
        (0.0078125, "0.007812"), (-0.0078125, "-0.007812"), (2.5e-7, "0.000000"), (-2.5e-7, "-0.000000"),
        (5e-7, "0.000000"), (1.5e-6, "0.000002"), (123.4567885, "123.456789"), (-0.0, "-0.000000"),
        (1.0 / 3.0, "0.333333"),
    ])
    func specificationVectors(value: Double, expected: String) {
        #expect(formatFixed6(value) == expected)
    }

    @Test func extremes() {
        #expect(formatFixed6(0.0) == "0.000000")
        #expect(formatFixed6(.leastNonzeroMagnitude) == "0.000000")
        #expect(formatFixed6(0.9999999) == "1.000000")
        #expect(formatFixed6(0x1p60) == "1152921504606846976.000000")
        #expect(formatFixed6(0x1p99) == "633825300114114700748351602688.000000")
    }

    @Test func hexadecimal() {
        #expect(formatHex(0) == "0000000000000000")
        #expect(formatHex((-9375.958958).bitPattern).count == 16)
        #expect(formatHex(0xc0c2_4ffa_bf22_ab9f) == "c0c24ffabf22ab9f")
    }

    @Test func fnv1a() {
        var hash = Fnv1a()
        #expect(formatHex(hash.value) == "cbf29ce484222325")
        hash.combine(UInt8(ascii: "a"))
        #expect(formatHex(hash.value) == "af63dc4c8601ec8c")  // published FNV-1a test vector

        var word = Fnv1a()
        word.combine(littleEndian: 0x0102)
        var single = Fnv1a()
        for byte: UInt8 in [2, 1, 0, 0, 0, 0, 0, 0] { single.combine(byte) }
        #expect(word == single)
    }
}
