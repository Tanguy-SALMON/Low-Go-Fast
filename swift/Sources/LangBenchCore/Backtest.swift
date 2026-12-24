import Foundation
import Synchronization

/// The units to run: every selected setting on every symbol, in unit order.
public struct Backtest: Sendable {
    public let symbols: [Candles]
    /// The settings that are run, `id` ascending.
    public let settings: [Setting]

    /// Keeps the settings whose `id` is a multiple of `step`.
    public init(symbols: [Candles], grid: [Setting], step: Int) {
        self.symbols = symbols
        settings = grid.filter { $0.id.isMultiple(of: step) }
    }

    /// Number of units to run.
    public var unitCount: Int { settings.count * symbols.count }

    /// Runs every unit and returns the results in unit order, whatever the thread count. One thread means
    /// the calling thread.
    public func run(threads: Int) -> [UnitResult] {
        var results = [UnitResult](repeating: UnitResult(), count: unitCount)
        results.withUnsafeMutableBufferPointer { slots in
            if threads == 1 {
                var simulator = makeSimulator()
                for unit in slots.indices {
                    slots[unit] = runUnit(unit, with: &simulator)
                }
            } else {
                runParallel(threads: threads, into: slots)
            }
        }
        return results
    }

    /// Starts the workers, which take units from a shared counter, and waits for all of them.
    private func runParallel(threads: Int, into buffer: UnsafeMutableBufferPointer<UnitResult>) {
        // Safe to share: the counter hands each index to one worker only, and `wait` keeps the buffer
        // alive until the last worker has left.
        nonisolated(unsafe) let slots = buffer
        let counter = UnitCounter()
        let workers = DispatchGroup()
        for _ in 0..<threads {
            workers.enter()
            Thread.detachNewThread {
                defer { workers.leave() }
                var simulator = makeSimulator()
                while let unit = counter.next(below: slots.count) {
                    slots[unit] = runUnit(unit, with: &simulator)
                }
            }
        }
        workers.wait()
    }

    private func makeSimulator() -> Simulator {
        Simulator(capacity: symbols.map(\.count).max() ?? 0)
    }

    private func runUnit(_ unit: Int, with simulator: inout Simulator) -> UnitResult {
        let (setting, symbol) = unit.quotientAndRemainder(dividingBy: symbols.count)
        return simulator.run(settings[setting], on: symbols[symbol])
    }
}

/// Hands out unit indices, each one once.
private final class UnitCounter: Sendable {
    private let value = Atomic<Int>(0)

    func next(below limit: Int) -> Int? {
        let unit = value.wrappingAdd(1, ordering: .relaxed).oldValue
        return unit < limit ? unit : nil
    }
}
