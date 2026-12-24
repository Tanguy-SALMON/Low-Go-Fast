import Foundation
import LangBenchCore

/// The command line: load the candles, run the units, write the results, print the summary.
@main
struct LangBench {
    #if BUILD_LIGHT
        private static let buildLabel = "light"
    #else
        private static let buildLabel = "none"
    #endif

    static func main() {
        do {
            try run(Arguments(Array(CommandLine.arguments.dropFirst())))
        } catch BenchError.usage(let reason) {
            fail(BenchError.usage(reason), code: 2)
        } catch {
            fail(error, code: 1)
        }
    }

    private static func run(_ arguments: Arguments) throws {
        let grid = Setting.grid()
        let clock = ContinuousClock()

        let loadStart = clock.now
        let symbols = try Candles.loadAll(from: arguments.dataDirectory)
        let loadTime = clock.now - loadStart

        let backtest = Backtest(symbols: symbols, grid: grid, step: arguments.step)
        let computeStart = clock.now
        let results = backtest.run(threads: arguments.threads)
        let computeTime = clock.now - computeStart

        let report = Report(backtest: backtest, results: results)
        let writeStart = clock.now
        try Data(report.resultsFile().utf8).write(to: URL(filePath: arguments.outputFile))
        let writeTime = clock.now - writeStart

        let bars = symbols.reduce(0) { $0 + $1.count }
        print("lang=swift build=\(buildLabel) threads=\(arguments.threads)")
        print("symbols=\(symbols.count) bars=\(bars) settings=\(grid.count) units=\(backtest.unitCount)")
        print(report.totalsLine())
        print("load_s=\(seconds(loadTime)) compute_s=\(seconds(computeTime)) write_s=\(seconds(writeTime))")
    }

    /// A duration in seconds with 3 decimals.
    private static func seconds(_ duration: Duration) -> String {
        String(format: "%.3f", duration / .seconds(1))
    }

    private static func fail(_ error: any Error, code: Int32) -> Never {
        FileHandle.standardError.write(Data("langbench: \(error)\n".utf8))
        exit(code)
    }
}
