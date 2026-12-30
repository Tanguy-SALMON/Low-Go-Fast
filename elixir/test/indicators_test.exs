defmodule Backtest.IndicatorsTest do
  use ExUnit.Case, async: true
  alias Backtest.Indicators

  test "EMA seeds with the mean then smooths" do
    assert Indicators.ema({1.0, 2.0, 3.0, 4.0, 5.0}, 2) == {0.0, 1.5, 2.5, 3.5, 4.5}
  end

  test "ATR on a constant true range" do
    h = List.to_tuple(for i <- 0..16, do: i + 1.0)
    l = List.to_tuple(for i <- 0..16, do: i * 1.0)
    c = List.to_tuple(for i <- 0..16, do: i + 0.5)
    assert Indicators.true_range(h, l, c, 1) == 1.5
    a = Indicators.atr(h, l, c)
    assert tuple_size(a) == 17
    assert Enum.map(14..16, &elem(a, &1)) == [1.5, 1.5, 1.5]
  end

  test "RSI follows Wilder smoothing" do
    r = Indicators.rsi({1.0, 2.0, 1.0, 3.0}, 2)
    assert elem(r, 2) == 50.0
    assert elem(r, 3) == 100.0 - 100.0 / 6.0
    assert Indicators.rsi_value(0.0, 0.0) == 50.0
    assert Indicators.rsi_value(1.0, 0.0) == 100.0
  end

  test "slope in bps of the close per bar" do
    s = Indicators.slope({1.0, 2.0, 3.0, 4.0, 5.0}, 3)
    assert elem(s, 2) == 1.0 / 3.0 * 10000.0
    assert elem(s, 4) == 1.0 / 5.0 * 10000.0
  end

  test "channel excludes the current bar" do
    {hh, ll} = Indicators.channel({1.0, 3.0, 2.0, 5.0, 4.0}, {0.5, 2.0, 1.0, 0.2, 3.0}, 2)
    assert Enum.map(2..4, &elem(hh, &1)) == [3.0, 3.0, 5.0]
    assert Enum.map(2..4, &elem(ll, &1)) == [0.5, 1.0, 0.2]
  end
end
