defmodule Backtest.Grid do
  @moduledoc "The parameter grid of SPEC section 6."

  @fields [
    :fast,
    :slow,
    :slope_len,
    :slope_min_c,
    :brk,
    :rsi_n,
    :rsi_hi,
    :kstop_t,
    :ktgt_t,
    :hold
  ]

  @doc "The setting fields in output order."
  @spec fields() :: [atom()]
  def fields, do: @fields

  @doc "All 2,304 settings as `{sid, setting}` in generation order."
  @spec settings() :: [{non_neg_integer(), map()}]
  def settings do
    for fast <- [5, 10, 20],
        slow <- [50, 100, 200],
        slope_len <- [20, 40],
        slope_min_c <- [10, 40],
        brk <- [20, 40],
        rsi_n <- [9, 14],
        rsi_hi <- [70, 80],
        kstop_t <- [15, 25],
        ktgt_t <- [20, 40],
        hold <- [60, 240] do
      %{
        fast: fast,
        slow: slow,
        slope_len: slope_len,
        slope_min_c: slope_min_c,
        brk: brk,
        rsi_n: rsi_n,
        rsi_hi: rsi_hi,
        kstop_t: kstop_t,
        ktgt_t: ktgt_t,
        hold: hold
      }
    end
    |> Enum.with_index(fn setting, sid -> {sid, setting} end)
  end
end
