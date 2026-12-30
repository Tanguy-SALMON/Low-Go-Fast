defmodule Backtest.Simulation do
  @moduledoc """
  One unit of work (SPEC sections 5 and 6): recompute every indicator for one
  symbol, then walk the bars and book the trades.
  """

  alias Backtest.{Fnv, Indicators}

  @doc """
  Runs `setting` on `symbol` and returns `{trades, wins, net, hash}`.
  """
  @spec run(map(), map()) :: {non_neg_integer(), non_neg_integer(), float(), non_neg_integer()}
  def run(symbol, setting) do
    %{open: o, high: h, low: l, close: c, n: n} = symbol
    {hh, ll} = Indicators.channel(h, l, setting.brk)

    ctx = %{
      o: o,
      h: h,
      l: l,
      c: c,
      ef: Indicators.ema(c, setting.fast),
      es: Indicators.ema(c, setting.slow),
      a: Indicators.atr(h, l, c),
      r: Indicators.rsi(c, setting.rsi_n),
      s: Indicators.slope(c, setting.slope_len),
      hh: hh,
      ll: ll,
      smin: setting.slope_min_c / 100.0,
      rsi_hi: :erlang.float(setting.rsi_hi),
      rsi_lo: :erlang.float(100 - setting.rsi_hi),
      ks: setting.kstop_t / 10.0,
      kt: setting.ktgt_t / 10.0,
      hold: setting.hold,
      warm: warm(setting),
      last: n - 1
    }

    bars(0, ctx, :flat, {0, 0, 0.0, Fnv.offset()})
  end

  @doc "First bar on which a signal may be taken."
  @spec warm(map()) :: non_neg_integer()
  def warm(s), do: Enum.max([s.slow - 1, s.fast - 1, 14, s.rsi_n, s.slope_len - 1, s.brk])

  defp bars(t, %{last: last}, _pos, acc) when t > last, do: acc

  defp bars(t, ctx, pos, acc) do
    {pos, acc} = manage(pos, t, ctx, acc)
    bars(t + 1, ctx, signal(pos, t, ctx), acc)
  end

  # Step 1: exit an open position on bar t if a row of the exit table fires.
  defp manage(:flat, _t, _ctx, acc), do: {:flat, acc}

  defp manage({side, ei, entry, stop, target} = pos, t, ctx, acc) do
    case exit_price(side, ei, stop, target, t, ctx) do
      nil -> {pos, acc}
      px -> {:flat, book(side, ei, entry, px, t, acc)}
    end
  end

  defp exit_price(1, ei, stop, target, t, ctx) do
    o = elem(ctx.o, t)

    cond do
      o <= stop -> o
      elem(ctx.l, t) <= stop -> stop
      o >= target -> o
      elem(ctx.h, t) >= target -> target
      true -> time_exit(ei, t, ctx)
    end
  end

  defp exit_price(-1, ei, stop, target, t, ctx) do
    o = elem(ctx.o, t)

    cond do
      o >= stop -> o
      elem(ctx.h, t) >= stop -> stop
      o <= target -> o
      elem(ctx.l, t) <= target -> target
      true -> time_exit(ei, t, ctx)
    end
  end

  defp time_exit(ei, t, ctx) do
    if t - ei + 1 >= ctx.hold or t == ctx.last, do: elem(ctx.c, t), else: nil
  end

  defp book(side, ei, entry, px, t, {trades, wins, net, hash}) do
    d = if side == 1, do: px - entry, else: entry - px
    q = d / entry
    g = q * 10000.0
    n = g - 10.0
    wins = if n > 0.0, do: wins + 1, else: wins
    side_byte = if side == 1, do: 1, else: 2
    {trades + 1, wins, net + n, Fnv.trade(hash, ei, t, side_byte)}
  end

  # Step 2: on a flat bar, look for an entry signal on the close of bar t.
  defp signal(:flat, t, %{warm: warm, last: last} = ctx) when t >= warm and t < last do
    a = elem(ctx.a, t)
    if a > 0.0, do: enter(direction(t, ctx), t, a, ctx), else: :flat
  end

  defp signal(pos, _t, _ctx), do: pos

  defp direction(t, ctx) do
    ef = elem(ctx.ef, t)
    es = elem(ctx.es, t)
    s = elem(ctx.s, t)
    r = elem(ctx.r, t)
    c = elem(ctx.c, t)

    cond do
      ef > es and s > ctx.smin and r < ctx.rsi_hi and c > elem(ctx.hh, t) -> 1
      ef < es and s < -ctx.smin and r > ctx.rsi_lo and c < elem(ctx.ll, t) -> -1
      true -> 0
    end
  end

  defp enter(0, _t, _a, _ctx), do: :flat

  defp enter(side, t, a, ctx) do
    entry = elem(ctx.o, t + 1)
    ds = ctx.ks * a
    dt = ctx.kt * a

    if side == 1,
      do: {1, t + 1, entry, entry - ds, entry + dt},
      else: {-1, t + 1, entry, entry + ds, entry - dt}
  end
end
