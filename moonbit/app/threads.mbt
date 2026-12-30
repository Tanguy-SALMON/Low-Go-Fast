///|
/// Work handed to one worker thread. Every object in it is a fresh copy owned
/// by that worker alone (MoonBit reference counts are not atomic).
priv struct Job {
  candles : Array[@lib.Candles]
  settings : Array[@lib.Setting]
  /// Unit numbers `u` to run, in increasing order.
  units : Array[Int32]
  max_bars : Int32
}

///|
/// Handle of a running worker thread.
#external
priv type Thread

///|
/// Start `f(job)` on a new thread; the thread takes ownership of `job`.
#owned(job)
extern "C" fn thread_spawn(
  f : FuncRef[(Job) -> Array[@lib.UnitResult]],
  job : Job,
) -> Thread = "bench_thread_spawn"

///|
/// Wait for a worker thread and take its result.
extern "C" fn thread_join(t : Thread) -> Array[@lib.UnitResult] = "bench_thread_join"

///|
/// Run the units of `job` in order on the current thread.
fn run_job(job : Job) -> Array[@lib.UnitResult] {
  let scratch = @lib.Scratch::new(job.max_bars)
  let nsym = job.candles.length()
  job.units.map(u => {
    @lib.run_unit(job.candles[u % nsym], job.settings[u / nsym], scratch)
  })
}

///|
/// Run `units` (increasing) and return their results in the same order.
/// `threads == 1` runs on the main thread; otherwise unit `j` of the list goes
/// to worker `j % threads`, and each worker gets its own copy of the inputs.
fn run_units(
  candles : Array[@lib.Candles],
  grid : Array[@lib.Setting],
  units : Array[Int32],
  max_bars : Int32,
  threads : Int32,
) -> Array[@lib.UnitResult] {
  if threads == 1 {
    return run_job({ candles, settings: grid, units, max_bars, })
  }
  let handles = Array::makei(threads, w => {
    let mine = []
    for j = w; j < units.length(); j = j + threads {
      mine.push(units[j])
    }
    let job = {
      candles: candles.map(c => c.copy()),
      settings: grid.map(s => s.copy()),
      units: mine,
      max_bars,
    }
    thread_spawn(j => run_job(j), job)
  })
  // Each unit's result goes into its own slot, in unit order.
  let slots : Array[@lib.UnitResult?] = Array::make(units.length(), None)
  for w, h in handles {
    let results = thread_join(h)
    for i, r in results {
      slots[w + i * threads] = Some(r)
    }
  }
  slots.map(r => r.unwrap())
}
