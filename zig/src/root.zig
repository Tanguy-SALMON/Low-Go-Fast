//! LangBench strategy backtest (see `../SPEC.md`): candles, indicators, simulation, grid, threads and output.
//!
//! Floating point: Zig's default float mode is `strict`, so every operation is rounded to f64 on its own and never
//! fused into a multiply-add. No file here may use `@setFloatMode` or `@mulAdd`.

pub const candles = @import("candles.zig");
pub const decimal = @import("decimal.zig");
pub const grid = @import("grid.zig");
pub const indicators = @import("indicators.zig");
pub const report = @import("report.zig");
pub const runner = @import("runner.zig");
pub const simulation = @import("simulation.zig");

test {
    @import("std").testing.refAllDecls(@This());
}
