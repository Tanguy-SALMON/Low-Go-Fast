defmodule Backtest.Indicators do
  @moduledoc """
  Indicators of SPEC section 4, each computed from the candle tuples.

  Every indicator returns a tuple of the same size as its input; entries before
  the first valid index hold `0.0` and are never read. Each formula step is one
  float operation, in the order the SPEC gives.
  """

  @doc "EMA(n) of the closes, seeded with the simple mean of the first `n` closes."
  @spec ema(tuple(), pos_integer()) :: tuple()
  def ema(c, n) do
    seed = sum(c, 0, n - 1, 0.0) / n
    alpha = 2.0 / (n + 1)
    ema_loop(c, n, tuple_size(c), alpha, seed, [seed | padding(n - 1)])
  end

  defp ema_loop(_c, i, size, _alpha, _prev, acc) when i == size, do: finish(acc)

  defp ema_loop(c, i, size, alpha, prev, acc) do
    d = elem(c, i) - prev
    m = alpha * d
    e = prev + m
    ema_loop(c, i + 1, size, alpha, e, [e | acc])
  end

  @doc "Wilder ATR(14)."
  @spec atr(tuple(), tuple(), tuple()) :: tuple()
  def atr(h, l, c) do
    seed = atr_seed(h, l, c, 1, 0.0) / 14.0
    atr_loop(h, l, c, 15, tuple_size(c), seed, [seed | padding(14)])
  end

  defp atr_seed(_h, _l, _c, 15, s), do: s
  defp atr_seed(h, l, c, i, s), do: atr_seed(h, l, c, i + 1, s + true_range(h, l, c, i))

  defp atr_loop(_h, _l, _c, i, size, _prev, acc) when i == size, do: finish(acc)

  defp atr_loop(h, l, c, i, size, prev, acc) do
    p = prev * 13.0
    q = p + true_range(h, l, c, i)
    a = q / 14.0
    atr_loop(h, l, c, i + 1, size, a, [a | acc])
  end

  @doc "True range of bar `i >= 1`: the largest of high-low, |high-prev close|, |low-prev close|."
  @spec true_range(tuple(), tuple(), tuple(), pos_integer()) :: float()
  def true_range(h, l, c, i) do
    hi = elem(h, i)
    lo = elem(l, i)
    prev = elem(c, i - 1)
    r = hi - lo
    a = abs(hi - prev)
    b = abs(lo - prev)
    m = if a > r, do: a, else: r
    if b > m, do: b, else: m
  end

  @doc "Wilder RSI(n) of the closes."
  @spec rsi(tuple(), pos_integer()) :: tuple()
  def rsi(c, n) do
    {sg, sl} = rsi_seed(c, 1, n, 0.0, 0.0)
    ag = sg / n
    al = sl / n
    acc = [rsi_value(ag, al) | padding(n)]
    rsi_loop(c, n + 1, tuple_size(c), :erlang.float(n), :erlang.float(n - 1), ag, al, acc)
  end

  defp rsi_seed(_c, i, n, sg, sl) when i > n, do: {sg, sl}

  defp rsi_seed(c, i, n, sg, sl) do
    {g, l} = change(c, i)
    rsi_seed(c, i + 1, n, sg + g, sl + l)
  end

  defp rsi_loop(_c, i, size, _nf, _nm1, _ag, _al, acc) when i == size, do: finish(acc)

  defp rsi_loop(c, i, size, nf, nm1, ag, al, acc) do
    {g, l} = change(c, i)
    pg = ag * nm1
    qg = pg + g
    ag = qg / nf
    pl = al * nm1
    ql = pl + l
    al = ql / nf
    rsi_loop(c, i + 1, size, nf, nm1, ag, al, [rsi_value(ag, al) | acc])
  end

  defp change(c, i) do
    d = elem(c, i) - elem(c, i - 1)
    g = if d > 0.0, do: d, else: 0.0
    l = if d < 0.0, do: -d, else: 0.0
    {g, l}
  end

  @doc "RSI from the average gain and average loss."
  @spec rsi_value(float(), float()) :: float()
  def rsi_value(ag, al) when al == 0.0 and ag == 0.0, do: 50.0
  def rsi_value(_ag, al) when al == 0.0, do: 100.0

  def rsi_value(ag, al) do
    rs = ag / al
    d = 1.0 + rs
    f = 100.0 / d
    100.0 - f
  end

  @doc "Linear-regression slope over `len` closes, in bps of the close per bar, computed directly."
  @spec slope(tuple(), pos_integer()) :: tuple()
  def slope(c, len) do
    half = (len - 1) / 2.0
    weights = for j <- 0..(len - 1), do: j - half
    sxx = len * (len * len - 1) / 12.0
    slope_loop(c, len - 1, tuple_size(c), len, weights, sxx, padding(len - 1))
  end

  defp slope_loop(_c, i, size, _len, _w, _sxx, acc) when i == size, do: finish(acc)

  defp slope_loop(c, i, size, len, weights, sxx, acc) do
    acc_sum = dot(weights, c, i - len + 1, 0.0)
    s = acc_sum / sxx
    a = s / elem(c, i)
    v = a * 10000.0
    slope_loop(c, i + 1, size, len, weights, sxx, [v | acc])
  end

  defp dot([], _c, _idx, acc), do: acc

  defp dot([w | ws], c, idx, acc) do
    p = w * elem(c, idx)
    dot(ws, c, idx + 1, acc + p)
  end

  @doc """
  Breakout channel over the previous `b` bars (bar `i` excluded), scanned directly.
  Returns `{highest_high, lowest_low}`.
  """
  @spec channel(tuple(), tuple(), pos_integer()) :: {tuple(), tuple()}
  def channel(h, l, b), do: channel_loop(h, l, b, b, tuple_size(h), padding(b), padding(b))

  defp channel_loop(_h, _l, _b, i, size, hh, ll) when i == size, do: {finish(hh), finish(ll)}

  defp channel_loop(h, l, b, i, size, hh, ll) do
    from = i - b
    hi = scan_max(h, from + 1, i, elem(h, from))
    lo = scan_min(l, from + 1, i, elem(l, from))
    channel_loop(h, l, b, i + 1, size, [hi | hh], [lo | ll])
  end

  defp scan_max(_t, j, stop, m) when j == stop, do: m

  defp scan_max(t, j, stop, m) do
    x = elem(t, j)
    scan_max(t, j + 1, stop, if(x > m, do: x, else: m))
  end

  defp scan_min(_t, j, stop, m) when j == stop, do: m

  defp scan_min(t, j, stop, m) do
    x = elem(t, j)
    scan_min(t, j + 1, stop, if(x < m, do: x, else: m))
  end

  defp sum(_t, i, last, s) when i > last, do: s
  defp sum(t, i, last, s), do: sum(t, i + 1, last, s + elem(t, i))

  defp padding(count), do: List.duplicate(0.0, count)

  defp finish(reversed), do: reversed |> :lists.reverse() |> List.to_tuple()
end
