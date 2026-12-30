//// One unit: indicators then the trading simulation (SPEC section 5).

import gleam/float
import gleam/int
import gleam/list
import langbench/array.{type Array}
import langbench/candles.{type Series}
import langbench/fnv
import langbench/grid.{type Setting}
import langbench/indicators

/// What one unit produces.
pub type UnitResult {
  UnitResult(trades: Int, wins: Int, net: Float, hash: Int)
}

/// Read-only inputs of the bar loop.
type Context {
  Context(
    bars: Int,
    warm: Int,
    hold: Int,
    open: Array(Float),
    high: Array(Float),
    low: Array(Float),
    close: Array(Float),
    ema_fast: Array(Float),
    ema_slow: Array(Float),
    atr: Array(Float),
    rsi: Array(Float),
    slope: Array(Float),
    channel_high: Array(Float),
    channel_low: Array(Float),
    smin: Float,
    rsi_hi: Float,
    rsi_lo: Float,
    kstop: Float,
    ktarget: Float,
  )
}

/// Recomputes every indicator from the candles and runs the simulation.
pub fn run(series: Series, s: Setting) -> UnitResult {
  let warm =
    [s.slow - 1, s.fast - 1, 14, s.rsi_n, s.slope_len - 1, s.brk]
    |> list.fold(0, int.max)
  let n = series.bars
  case n < warm + 2 {
    // No bar can both pass the warm-up and have a next bar to fill on.
    True -> UnitResult(0, 0, 0.0, fnv.offset)
    False -> {
      let ctx =
        Context(
          bars: n,
          warm:,
          hold: s.hold,
          open: series.open,
          high: series.high,
          low: series.low,
          close: series.close,
          ema_fast: indicators.ema(series.close, n, s.fast),
          ema_slow: indicators.ema(series.close, n, s.slow),
          atr: indicators.atr(series.high, series.low, series.close, n),
          rsi: indicators.rsi(series.close, n, s.rsi_n),
          slope: indicators.slope(series.close, n, s.slope_len),
          channel_high: indicators.channel_high(series.high, n, s.brk),
          channel_low: indicators.channel_low(series.low, n, s.brk),
          smin: int.to_float(s.slope_min_c) /. 100.0,
          rsi_hi: int.to_float(s.rsi_hi),
          rsi_lo: int.to_float(100 - s.rsi_hi),
          kstop: int.to_float(s.kstop_t) /. 10.0,
          ktarget: int.to_float(s.ktgt_t) /. 10.0,
        )
      flat(ctx, 0, UnitResult(0, 0, 0.0, fnv.offset))
    }
  }
}

/// Bar `t` with no open position: step 2 only.
fn flat(ctx: Context, t: Int, acc: UnitResult) -> UnitResult {
  case t < ctx.bars {
    False -> acc
    True -> signal(ctx, t, acc)
  }
}

/// Bar `t` with an open position: step 1, then step 2 if it closed.
fn holding(
  ctx: Context,
  t: Int,
  side: Int,
  ei: Int,
  entry: Float,
  stop: Float,
  target: Float,
  acc: UnitResult,
) -> UnitResult {
  case exit_price(ctx, t, side, ei, stop, target) {
    Error(Nil) -> holding(ctx, t + 1, side, ei, entry, stop, target, acc)
    Ok(px) -> signal(ctx, t, book(acc, side, ei, t, entry, px))
  }
}

/// Step 1: the exit price if one of the five rows fires on bar `t`.
fn exit_price(
  ctx: Context,
  t: Int,
  side: Int,
  ei: Int,
  stop: Float,
  target: Float,
) -> Result(Float, Nil) {
  let o = array.get(ctx.open, t)
  let h = array.get(ctx.high, t)
  let l = array.get(ctx.low, t)
  let timed_out = t - ei + 1 >= ctx.hold || t == ctx.bars - 1
  case side {
    1 ->
      case Nil {
        _ if o <=. stop -> Ok(o)
        _ if l <=. stop -> Ok(stop)
        _ if o >=. target -> Ok(o)
        _ if h >=. target -> Ok(target)
        _ if timed_out -> Ok(array.get(ctx.close, t))
        _ -> Error(Nil)
      }
    _ ->
      case Nil {
        _ if o >=. stop -> Ok(o)
        _ if h >=. stop -> Ok(stop)
        _ if o <=. target -> Ok(o)
        _ if l <=. target -> Ok(target)
        _ if timed_out -> Ok(array.get(ctx.close, t))
        _ -> Error(Nil)
      }
  }
}

/// Books a closed trade into the accumulators.
fn book(
  acc: UnitResult,
  side: Int,
  ei: Int,
  t: Int,
  entry: Float,
  px: Float,
) -> UnitResult {
  let #(d, side_byte) = case side {
    1 -> #(px -. entry, 1)
    _ -> #(entry -. px, 2)
  }
  let q = d /. entry
  let g = q *. 10_000.0
  let n = g -. 10.0
  let wins = case n >. 0.0 {
    True -> acc.wins + 1
    False -> acc.wins
  }
  UnitResult(
    trades: acc.trades + 1,
    wins:,
    net: acc.net +. n,
    hash: fnv.trade(acc.hash, ei, t, side_byte),
  )
}

/// Step 2: a signal on the close of bar `t` opens a position filled at `O[t+1]`.
fn signal(ctx: Context, t: Int, acc: UnitResult) -> UnitResult {
  let a = case t >= ctx.warm && t <= ctx.bars - 2 {
    True -> array.get(ctx.atr, t)
    False -> 0.0
  }
  case a >. 0.0 {
    False -> flat(ctx, t + 1, acc)
    True -> {
      let ef = array.get(ctx.ema_fast, t)
      let es = array.get(ctx.ema_slow, t)
      let s = array.get(ctx.slope, t)
      let r = array.get(ctx.rsi, t)
      let c = array.get(ctx.close, t)
      let long =
        ef >. es
        && s >. ctx.smin
        && r <. ctx.rsi_hi
        && c >. array.get(ctx.channel_high, t)
      let short =
        ef <. es
        && s <. float.negate(ctx.smin)
        && r >. ctx.rsi_lo
        && c <. array.get(ctx.channel_low, t)
      case long, short {
        False, False -> flat(ctx, t + 1, acc)
        _, _ -> {
          let entry = array.get(ctx.open, t + 1)
          let ds = ctx.kstop *. a
          let dt = ctx.ktarget *. a
          case long {
            True ->
              holding(
                ctx,
                t + 1,
                1,
                t + 1,
                entry,
                entry -. ds,
                entry +. dt,
                acc,
              )
            False ->
              holding(
                ctx,
                t + 1,
                -1,
                t + 1,
                entry,
                entry +. ds,
                entry -. dt,
                acc,
              )
          }
        }
      }
    }
  }
}
