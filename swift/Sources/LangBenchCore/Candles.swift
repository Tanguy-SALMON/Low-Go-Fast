import Foundation

/// The candles of one symbol, one array per column, indexed by bar.
public struct Candles: Equatable, Sendable {
    public let symbol: String
    public internal(set) var timestamps: [Int] = []
    public internal(set) var open: [Double] = []
    public internal(set) var high: [Double] = []
    public internal(set) var low: [Double] = []
    public internal(set) var close: [Double] = []

    /// Number of bars.
    public var count: Int { close.count }

    init(symbol: String) {
        self.symbol = symbol
    }
}

extension Candles {
    /// Loads every regular `.csv` file of a folder, sorted by file name in byte order.
    public static func loadAll(from directory: String) throws -> [Candles] {
        let files = try FileManager.default
            .contentsOfDirectory(
                at: URL(filePath: directory, directoryHint: .isDirectory),
                includingPropertiesForKeys: [.isRegularFileKey]
            )
            .filter { file in
                try file.lastPathComponent.hasSuffix(".csv")
                    && file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
            }
            .sorted { $0.lastPathComponent.utf8.lexicographicallyPrecedes($1.lastPathComponent.utf8) }
        guard !files.isEmpty else { throw BenchError.noCandleFiles(directory: directory) }
        return try files.map { file in
            let symbol = String(file.lastPathComponent.dropLast(".csv".count))
            return try Candles(symbol: symbol, csv: [UInt8](Data(contentsOf: file)))
        }
    }

    /// Parses `ts,open,high,low,close,volume` lines. Any violation is an error: nothing is repaired.
    init(symbol: String, csv: [UInt8]) throws(BenchError) {
        self.init(symbol: symbol)
        var lineNumber = 0
        var start = 0
        while start < csv.count {
            let newline = csv[start...].firstIndex(of: Ascii.lineFeed) ?? csv.count
            var line = csv[start..<newline]
            if line.last == Ascii.carriageReturn { line.removeLast() }
            lineNumber += 1
            start = newline + 1
            if line.isEmpty { continue }
            if let reason = append(line: line) {
                throw .invalidCandle(symbol: symbol, line: lineNumber, reason: reason)
            }
        }
    }

    /// Parses one line and appends its candle; returns the reason when the line is invalid.
    private mutating func append(line: ArraySlice<UInt8>) -> String? {
        let fields = line.split(separator: Ascii.comma, omittingEmptySubsequences: false)
        guard fields.count == 6 else { return "expected 6 fields, got \(fields.count)" }
        guard let timestamp = parseInteger(fields[0]) else { return "bad timestamp" }
        if let previous = timestamps.last, timestamp <= previous {
            return "timestamp \(timestamp) does not follow \(previous)"
        }
        guard let open = parseDecimal(fields[1]) else { return "bad open" }
        guard let high = parseDecimal(fields[2]) else { return "bad high" }
        guard let low = parseDecimal(fields[3]) else { return "bad low" }
        guard let close = parseDecimal(fields[4]) else { return "bad close" }
        guard !fields[5].isEmpty else { return "missing volume" }

        timestamps.append(timestamp)
        self.open.append(open)
        self.high.append(high)
        self.low.append(low)
        self.close.append(close)
        return nil
    }
}
