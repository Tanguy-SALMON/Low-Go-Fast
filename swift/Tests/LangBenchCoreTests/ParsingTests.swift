import Testing

@testable import LangBenchCore

private func bytes(_ text: String) -> ArraySlice<UInt8> { ArraySlice(text.utf8) }

@Suite struct ParsingTests {
    @Test(arguments: [
        ("0.1902", 0.1902), ("78205.42", 78205.42), ("-1.5", -1.5), ("42", 42.0), ("0.00001", 0.00001),
        ("123456789012345", 123_456_789_012_345.0), ("0.12345678901234", 0.12345678901234),
    ])
    func decimalIsExact(text: String, expected: Double) {
        #expect(parseDecimal(bytes(text)) == expected)
    }

    @Test(arguments: ["", "-", ".", "1.", ".5", "1.2.3", "1e5", "+1", " 1", "--1", "1234567890123456"])
    func badDecimalIsRejected(text: String) {
        #expect(parseDecimal(bytes(text)) == nil)
    }

    @Test func integers() {
        #expect(parseInteger(bytes("1793796180")) == 1_793_796_180)
        #expect(parseInteger(bytes("-60")) == -60)
        for bad in ["", "-", "1.0", "x", "99999999999999999999"] {
            #expect(parseInteger(bytes(bad)) == nil)
        }
    }

    @Test func candleLines() throws {
        let candles = try Candles(symbol: "T", csv: Array("60,1,2,0.5,1.5,9\r\n\n120,1.5,3,1,2,9".utf8))
        #expect(candles.timestamps == [60, 120])
        #expect(candles.open == [1, 1.5])
        #expect(candles.high == [2, 3])
        #expect(candles.low == [0.5, 1])
        #expect(candles.close == [1.5, 2])
    }

    @Test(arguments: [
        "60,1,1,1,1", "60,1,1,1,1,1,1", "60,1,1,1,1,", "x,1,1,1,1,1", "60,1,a,1,1,1", "0,1,1,1,1,1",
        "-1,1,1,1,1,1",
    ])
    func badLineStopsTheLoad(line: String) {
        let error = #expect(throws: BenchError.self) {
            try Candles(symbol: "T", csv: Array("0,1,1,1,1,1\n\(line)\n".utf8))
        }
        guard case .invalidCandle("T", 2, _) = error else {
            Issue.record("unexpected error \(String(describing: error))")
            return
        }
    }

    @Test func missingFolderIsAnError() {
        #expect(throws: (any Error).self) { try Candles.loadAll(from: "/nonexistent-langbench") }
    }

    @Test func commandLine() throws {
        let arguments = try Arguments(["data", "out.txt", "10"])
        #expect(arguments.threads == 10)
        #expect(arguments.step == 1)
        #expect(try Arguments(["data", "out.txt", "1", "16"]).step == 16)
        for bad in [
            ["d", "o"], ["d", "o", "0"], ["d", "o", "x"], ["d", "o", "1", "0"], ["d", "o", "1", "1", "1"],
        ] {
            #expect(throws: BenchError.self) { try Arguments(bad) }
        }
    }
}
