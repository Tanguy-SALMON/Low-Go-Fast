//! Runs the units on one or more threads (SPEC section 7).

use std::num::NonZeroUsize;
use std::sync::{Mutex, PoisonError};
use std::thread;

use crate::candles::Candles;
use crate::grid::Setting;
use crate::indicators::Indicators;
use crate::simulation::{UnitResult, simulate};

/// One symbol with one setting.
#[derive(Debug, Clone, Copy)]
pub struct Unit<'a> {
    /// Setting to run.
    pub setting: &'a Setting,
    /// Candles to run it on.
    pub candles: &'a Candles,
}

impl Unit<'_> {
    /// Recomputes every indicator, then simulates; only the buffers of `scratch` are reused.
    fn run(&self, scratch: &mut Indicators) -> UnitResult {
        scratch.compute(self.candles, self.setting);
        simulate(self.candles, self.setting, scratch)
    }
}

/// The units in output order: settings outermost, symbols innermost.
pub fn units<'a>(
    settings: &'a [Setting],
    symbols: &'a [Candles],
) -> impl Iterator<Item = Unit<'a>> {
    settings.iter().flat_map(move |setting| {
        symbols
            .iter()
            .map(move |candles| Unit { setting, candles })
    })
}

/// Runs every unit and returns the results in unit order, whatever the number of threads.
pub fn run(settings: &[Setting], symbols: &[Candles], threads: NonZeroUsize) -> Vec<UnitResult> {
    let mut results = vec![UnitResult::default(); settings.len() * symbols.len()];
    let jobs = units(settings, symbols).zip(&mut results);
    if threads.get() == 1 {
        let mut scratch = Indicators::default();
        for (unit, slot) in jobs {
            *slot = unit.run(&mut scratch);
        }
    } else {
        run_parallel(jobs, threads);
    }
    results
}

/// Spawns the workers, which take the next job from a shared queue until it is empty; returns when all are done.
fn run_parallel<'a>(
    jobs: impl Iterator<Item = (Unit<'a>, &'a mut UnitResult)> + Send,
    threads: NonZeroUsize,
) {
    let queue = Mutex::new(jobs);
    thread::scope(|scope| {
        for _ in 0..threads.get() {
            scope.spawn(|| {
                let mut scratch = Indicators::default();
                loop {
                    // The lock is released at the end of this statement, before the unit runs.
                    let job = queue.lock().unwrap_or_else(PoisonError::into_inner).next();
                    let Some((unit, slot)) = job else { break };
                    *slot = unit.run(&mut scratch);
                }
            });
        }
    });
}
