defmodule Backtest.FormatTest do
  use ExUnit.Case, async: true
  alias Backtest.{CLI, Fnv, Format}

  test "SPEC 8.4 test vectors" do
    vectors = [
      {0.0078125, "0.007812"},
      {-0.0078125, "-0.007812"},
      {2.5e-7, "0.000000"},
      {-2.5e-7, "-0.000000"},
      {5.0e-7, "0.000000"},
      {1.5e-6, "0.000002"},
      {123.4567885, "123.456789"},
      {-0.0, "-0.000000"},
      {1 / 3, "0.333333"},
      {-9375.958958, "-9375.958958"}
    ]

    for {x, want} <- vectors, do: assert(Format.fixed6(x) == want, "#{x}")
  end

  test "float bits and hex" do
    assert Format.float_bits(1.0) == "3ff0000000000000"
    assert Format.hex16(Fnv.offset()) == "cbf29ce484222325"
    assert Format.hex16(255) == "00000000000000ff"
  end

  test "FNV-1a of one byte" do
    assert Fnv.byte(Fnv.offset(), ?a) == 0xAF63DC4C8601EC8C
  end

  test "argument parsing" do
    assert {:ok, %{threads: 4, step: 1}} = CLI.parse_args(["d", "o", "4"])
    assert {:ok, %{step: 16}} = CLI.parse_args(["d", "o", "1", "16"])
    assert CLI.parse_args(["d", "o"]) == :error
    assert CLI.parse_args(["d", "o", "0"]) == :error
    assert CLI.parse_args(["d", "o", "1", "x"]) == :error
    assert CLI.parse_args(["d", "o", "1", "2", "3"]) == :error
  end
end
