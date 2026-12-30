defmodule Backtest.Fnv do
  @moduledoc "FNV-1a 64-bit hashing (SPEC section 8.3)."

  import Bitwise

  @offset 0xCBF29CE484222325
  @prime 0x100000001B3
  @mask 0xFFFFFFFFFFFFFFFF

  @doc "The FNV-1a offset basis."
  @spec offset() :: non_neg_integer()
  def offset, do: @offset

  @doc "Feeds one byte."
  @spec byte(non_neg_integer(), byte()) :: non_neg_integer()
  def byte(h, x), do: bxor(h, x) * @prime &&& @mask

  @doc "Feeds an unsigned 64-bit integer as 8 bytes, little-endian."
  @spec u64(non_neg_integer(), non_neg_integer()) :: non_neg_integer()
  def u64(h, v) do
    Enum.reduce(0..7, h, fn i, acc -> byte(acc, v >>> (8 * i) &&& 0xFF) end)
  end

  @doc "Feeds one trade: entry index, exit index, side byte."
  @spec trade(non_neg_integer(), non_neg_integer(), non_neg_integer(), byte()) ::
          non_neg_integer()
  def trade(h, ei, t, side_byte), do: h |> u64(ei) |> u64(t) |> byte(side_byte)
end
