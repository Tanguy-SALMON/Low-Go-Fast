defmodule Backtest.Loader do
  @moduledoc """
  Loads the candle files of a data directory (SPEC section 3).

  Each symbol becomes a map with the symbol `:name`, the bar count `:n` and the
  `:open`, `:high`, `:low`, `:close` columns as tuples of floats.
  """

  @pow10 {1.0, 10.0, 100.0, 1.0e3, 1.0e4, 1.0e5, 1.0e6, 1.0e7, 1.0e8, 1.0e9, 1.0e10, 1.0e11,
          1.0e12, 1.0e13, 1.0e14, 1.0e15}
  @max_mantissa 999_999_999_999_999

  @doc "Lists the `.csv` files of `dir` in byte order and parses each one."
  @spec load_dir(Path.t()) :: {:ok, [map()]} | {:error, String.t()}
  def load_dir(dir) do
    with {:ok, names} <- File.ls(dir) do
      names
      |> Enum.filter(&(String.ends_with?(&1, ".csv") and File.regular?(Path.join(dir, &1))))
      |> Enum.sort()
      |> load_files(dir, [])
    else
      {:error, reason} -> {:error, "cannot list #{dir}: #{:file.format_error(reason)}"}
    end
  end

  defp load_files([], _dir, acc), do: {:ok, Enum.reverse(acc)}

  defp load_files([name | rest], dir, acc) do
    path = Path.join(dir, name)

    with {:ok, bin} <- read(path),
         {:ok, symbol} <- parse_file(Path.rootname(name), bin) do
      load_files(rest, dir, [symbol | acc])
    else
      {:error, msg} -> {:error, "#{path}: #{msg}"}
    end
  end

  defp read(path) do
    case File.read(path) do
      {:ok, bin} -> {:ok, bin}
      {:error, reason} -> {:error, :file.format_error(reason) |> to_string()}
    end
  end

  @doc "Parses the content of one candle file into a symbol map."
  @spec parse_file(String.t(), binary()) :: {:ok, map()} | {:error, String.t()}
  def parse_file(name, bin) do
    bin
    |> :binary.split("\n", [:global])
    |> parse_lines(1, nil, [])
    |> case do
      {:ok, rows} -> {:ok, to_symbol(name, rows)}
      error -> error
    end
  end

  defp parse_lines([], _line_no, _prev_ts, acc), do: {:ok, Enum.reverse(acc)}

  defp parse_lines([line | rest], line_no, prev_ts, acc) do
    case strip_cr(line) do
      "" ->
        parse_lines(rest, line_no + 1, prev_ts, acc)

      text ->
        case parse_line(text) do
          {:ok, {ts, _, _, _, _}} when prev_ts != nil and ts <= prev_ts ->
            {:error, "line #{line_no}: timestamp not strictly increasing"}

          {:ok, {ts, _, _, _, _} = row} ->
            parse_lines(rest, line_no + 1, ts, [row | acc])

          {:error, msg} ->
            {:error, "line #{line_no}: #{msg}"}
        end
    end
  end

  defp strip_cr(line) do
    size = byte_size(line) - 1

    case line do
      <<body::binary-size(^size), ?\r>> -> body
      _ -> line
    end
  end

  @doc "Parses one candle line `ts,open,high,low,close,volume` into `{ts, o, h, l, c}`."
  @spec parse_line(binary()) :: {:ok, tuple()} | {:error, String.t()}
  def parse_line(line) do
    with [ts, o, h, l, c, vol] <- :binary.split(line, ",", [:global]),
         true <- vol != "" || {:error, "empty volume"},
         {:ok, ts} <- parse_int(ts),
         {:ok, o} <- parse_decimal(o),
         {:ok, h} <- parse_decimal(h),
         {:ok, l} <- parse_decimal(l),
         {:ok, c} <- parse_decimal(c) do
      {:ok, {ts, o, h, l, c}}
    else
      fields when is_list(fields) -> {:error, "expected 6 fields, got #{length(fields)}"}
      error -> error
    end
  end

  @doc "Parses a signed decimal integer."
  @spec parse_int(binary()) :: {:ok, integer()} | {:error, String.t()}
  def parse_int(<<?-, rest::binary>>) do
    with {:ok, v} <- parse_int(rest), do: {:ok, -v}
  end

  def parse_int(bin) do
    case digits(bin, 0, 0) do
      {v, count, ""} when count > 0 -> {:ok, v}
      _ -> {:error, "bad integer #{inspect(bin)}"}
    end
  end

  @doc """
  Parses `[-]digits[.digits]` exactly: the digits as an integer `m`, divided once
  by `10^k` where `k` is the number of digits after the dot.
  """
  @spec parse_decimal(binary()) :: {:ok, float()} | {:error, String.t()}
  def parse_decimal(<<?-, rest::binary>>) do
    with {:ok, v} <- parse_unsigned(rest), do: {:ok, -v}
  end

  def parse_decimal(bin), do: parse_unsigned(bin)

  defp parse_unsigned(bin) do
    case digits(bin, 0, 0) do
      {m, n, <<?., frac::binary>>} when n > 0 ->
        case digits(frac, m, 0) do
          {m2, k, ""} when k > 0 -> scale(m2, k, bin)
          _ -> {:error, "bad decimal #{inspect(bin)}"}
        end

      {m, n, ""} when n > 0 ->
        scale(m, 0, bin)

      _ ->
        {:error, "bad decimal #{inspect(bin)}"}
    end
  end

  defp scale(m, _k, bin) when m > @max_mantissa, do: {:error, "too many digits #{inspect(bin)}"}
  defp scale(m, 0, _bin), do: {:ok, :erlang.float(m)}
  defp scale(m, k, _bin) when k <= 15, do: {:ok, :erlang.float(m) / elem(@pow10, k)}
  defp scale(_m, _k, bin), do: {:error, "too many digits #{inspect(bin)}"}

  defp digits(<<d, rest::binary>>, acc, count) when d in ?0..?9,
    do: digits(rest, acc * 10 + (d - ?0), count + 1)

  defp digits(rest, acc, count), do: {acc, count, rest}

  defp to_symbol(name, rows) do
    %{
      name: name,
      n: length(rows),
      open: rows |> Enum.map(&elem(&1, 1)) |> List.to_tuple(),
      high: rows |> Enum.map(&elem(&1, 2)) |> List.to_tuple(),
      low: rows |> Enum.map(&elem(&1, 3)) |> List.to_tuple(),
      close: rows |> Enum.map(&elem(&1, 4)) |> List.to_tuple()
    }
  end
end
