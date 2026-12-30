defmodule Backtest.LoaderTest do
  use ExUnit.Case, async: true
  alias Backtest.Loader

  test "parses decimals exactly" do
    assert Loader.parse_decimal("0.1902") == {:ok, 1902 / 10000.0}
    assert Loader.parse_decimal("-12.5") == {:ok, -12.5}
    assert Loader.parse_decimal("42") == {:ok, 42.0}
    assert Loader.parse_decimal("0.1") == {:ok, 0.1}
  end

  test "rejects malformed decimals" do
    for bad <- ["", "-", "1.", ".5", "1e5", "1,5", "+1", "1.2.3", "1234567890123456"] do
      assert {:error, _} = Loader.parse_decimal(bad), "accepted #{inspect(bad)}"
    end
  end

  test "parses a line and checks its fields" do
    assert Loader.parse_line("10,1.5,2,1,1.75,3") == {:ok, {10, 1.5, 2.0, 1.0, 1.75}}
    assert {:error, "expected 6 fields" <> _} = Loader.parse_line("10,1.5,2,1,1.75")
    assert {:error, "empty volume"} = Loader.parse_line("10,1.5,2,1,1.75,")
    assert {:error, _} = Loader.parse_line("x,1.5,2,1,1.75,3")
  end

  test "parses a file, strips CR and skips empty lines" do
    {:ok, sym} = Loader.parse_file("ZQX", "1,1,2,0.5,1.5,9\r\n\n2,1.5,2,1,1.75,9\n")
    assert sym.name == "ZQX"
    assert sym.n == 2
    assert sym.close == {1.5, 1.75}
  end

  test "rejects non-increasing timestamps" do
    assert {:error, "line 2: " <> _} = Loader.parse_file("ZQX", "2,1,1,1,1,1\n2,1,1,1,1,1\n")
  end
end
