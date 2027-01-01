//! Runs every unit (one setting on one symbol), on one or several threads.

use std.sync.{AtomicI64, Mutex}
use std.thread
use candles.{Candles}
use grid.{Setting}
use strategy
use strategy.{Scratch, UnitResult}

/// The result of every unit, as shared by the workers. A bare
/// `Mutex[Vec[UnitResult]]` does not build (see bugs/mutex_imported_struct).
struct Slots { results: Vec[UnitResult] }

fn longest(symbols: Vec[Candles]) -> i64 {
    var bars: i64 = 0
    for c in symbols {
        if c.len() > bars { bars = c.len() }
    }
    bars
}

/// Runs unit number `u`, counted over the settings that were kept.
fn run_one(symbols: Vec[Candles], settings: Vec[Setting], u: i64, mut scratch: Scratch) -> UnitResult
    requires symbols.len() > 0
{
    strategy.run_unit(symbols[u % symbols.len()], settings[u / symbols.len()], mut scratch)
}

/// Runs all units and returns their results in unit order.
///
/// One thread means the calling thread. Otherwise `threads` workers take the
/// next unit number in turn, so the order of execution varies and the result
/// does not. Throws if a worker cannot be started.
pub fn run_all(symbols: Vec[Candles], settings: Vec[Setting], threads: i64) -> Vec[UnitResult] throws str
    requires symbols.len() > 0 && threads >= 1
{
    let units = symbols.len() * settings.len()
    let bars = longest(symbols)
    var results: Vec[UnitResult] = Vec.with_capacity(units)
    if threads == 1 {
        var scratch = Scratch.new(bars)
        for u in 0..units { results.push(run_one(symbols, settings, u, mut scratch)) }
        return results
    }

    for _u in 0..units { results.push(UnitResult.empty()) }
    let shared = Mutex.new(Slots { results: take results })
    let next = AtomicI64.new(0)
    let started = AtomicI64.new(0)
    thread.scope(|s: thread.Scope| {
        for _w in 0..threads {
            let ok = s.spawn(|| {
                var scratch = Scratch.new(bars)
                while true {
                    let u = next.fetch_add(1)
                    if u >= units { break }
                    let r = run_one(symbols, settings, u, mut scratch)
                    shared.with_lock(|mut slots: Slots| { slots.results[u] = r })
                }
            })
            if ok { let _ = started.fetch_add(1) }
        }
    })
    check started.load() == threads else throw "cannot start $threads threads"
    let slots = shared.into_inner()
    take slots.results
}
