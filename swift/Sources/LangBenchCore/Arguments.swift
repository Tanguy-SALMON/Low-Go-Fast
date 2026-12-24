/// The parsed command line: `<data_dir> <out_file> <threads> [step]`.
public struct Arguments: Equatable, Sendable {
    public let dataDirectory: String
    public let outputFile: String
    public let threads: Int
    public let step: Int

    /// Parses the arguments that follow the program name.
    /// - Throws: `BenchError.usage` on a wrong count or a value that is not an integer >= 1.
    public init(_ arguments: [String]) throws(BenchError) {
        guard arguments.count == 3 || arguments.count == 4 else {
            throw .usage("expected 3 or 4 arguments, got \(arguments.count)")
        }
        dataDirectory = arguments[0]
        outputFile = arguments[1]
        threads = try Self.positiveInteger(arguments[2], name: "threads")
        step = arguments.count == 4 ? try Self.positiveInteger(arguments[3], name: "step") : 1
    }

    private static func positiveInteger(_ text: String, name: String) throws(BenchError) -> Int {
        guard let value = Int(text), value >= 1 else {
            throw .usage("\(name) must be an integer >= 1, got '\(text)'")
        }
        return value
    }
}
