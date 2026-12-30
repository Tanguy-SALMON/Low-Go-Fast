defmodule Backtest.Format do
  @moduledoc "Number formatting of SPEC section 8."

  import Bitwise

  @doc """
  Formats a float with exactly 6 decimals: the exact binary value correctly
  rounded, ties to even, with `-` whenever the sign bit is set.
  """
  @spec fixed6(float()) :: String.t()
  def fixed6(x) do
    <<sign::1, exp::11, frac::52>> = <<x::float>>
    {m, e} = if exp == 0, do: {frac, -1074}, else: {frac + (1 <<< 52), exp - 1075}
    q = shift(m * 15625, e + 6)
    frac_digits = q |> rem(1_000_000) |> Integer.to_string() |> String.pad_leading(6, "0")
    "#{if sign == 1, do: "-"}#{div(q, 1_000_000)}.#{frac_digits}"
  end

  # p * 2^s as an integer, rounding half to even when s < 0.
  defp shift(p, s) when s >= 0, do: p <<< s

  defp shift(p, s) do
    bits = -s
    q = p >>> bits
    r = p - (q <<< bits)
    half = 1 <<< (bits - 1)

    cond do
      r > half -> q + 1
      r == half -> q + (q &&& 1)
      true -> q
    end
  end

  @doc "The 64 bits of a float as 16 lowercase hex digits."
  @spec float_bits(float()) :: String.t()
  def float_bits(x) do
    <<bits::64>> = <<x::float>>
    hex16(bits)
  end

  @doc "An unsigned 64-bit integer as 16 lowercase zero-padded hex digits."
  @spec hex16(non_neg_integer()) :: String.t()
  def hex16(v), do: v |> Integer.to_string(16) |> String.downcase() |> String.pad_leading(16, "0")
end
