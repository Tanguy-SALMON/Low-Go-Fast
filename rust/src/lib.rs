//! LangBench strategy backtest, implemented from `../SPEC.md` (section numbers in the comments refer to it).
//!
//! Floating point: every step of a formula is one `f64` operation. Rust never contracts `a * b + c` into a fused
//! multiply-add (that needs an explicit `f64::mul_add`), so results are the same at every optimisation level.

pub mod candles;
pub mod error;
pub mod fnv;
pub mod grid;
pub mod indicators;
pub mod report;
pub mod runner;
pub mod simulation;
