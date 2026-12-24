/// Everything that can stop a run, with a message fit for stderr.
public enum BenchError: Error, Equatable, CustomStringConvertible {
    /// The command line is wrong (exit code 2).
    case usage(String)
    /// The data folder holds no `.csv` file.
    case noCandleFiles(directory: String)
    /// A candle line breaks the format; `line` is 1-based.
    case invalidCandle(symbol: String, line: Int, reason: String)

    public var description: String {
        switch self {
        case .usage(let reason):
            "\(reason)\nusage: langbench <data_dir> <out_file> <threads> [step]"
        case .noCandleFiles(let directory):
            "no .csv file in \(directory)"
        case .invalidCandle(let symbol, let line, let reason):
            "\(symbol).csv:\(line): \(reason)"
        }
    }
}
