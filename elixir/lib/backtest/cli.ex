defmodule Backtest.CLI do
  @moduledoc """
  Command line entry point: `<data_dir> <out_file> <threads> [step]` (SPEC section 1).
  """

  alias Backtest.{Fnv, Format, Grid, Loader, Simulation}

  @build_label Application.compile_env(:backtest, :build_label, "none")
  @usage "usage: backtest <data_dir> <out_file> <threads> [step]"
  @header "sid,symbol,fast,slow,slope_len,slope_min_c,brk,rsi_n,rsi_hi,kstop_t,ktgt_t,hold,trades,wins,net_bps,net_bits,hash\n"
  @candles_key {__MODULE__, :symbols}

  @doc "Runs the backtest; halts with code 2 on bad arguments and 1 on load errors."
  @spec main([String.t()]) :: :ok
  def main(argv) do
    case parse_args(argv) do
      {:ok, args} -> run(args)
      :error -> halt(2, @usage)
    end
  end

  @doc "Parses the command line arguments."
  @spec parse_args([String.t()]) :: {:ok, map()} | :error
  def parse_args([data_dir, out_file, threads]),
    do: parse_args([data_dir, out_file, threads, "1"])

  def parse_args([data_dir, out_file, threads, step]) do
    with {:ok, threads} <- positive_int(threads),
         {:ok, step} <- positive_int(step) do
      {:ok, %{data_dir: data_dir, out_file: out_file, threads: threads, step: step}}
    end
  end

  def parse_args(_argv), do: :error

  defp positive_int(text) do
    case Integer.parse(text) do
      {n, ""} when n >= 1 -> {:ok, n}
      _ -> :error
    end
  end

  defp run(args) do
    {load_s, symbols} = timed(fn -> load!(args.data_dir) end)
    # Read-only candles shared by every worker process without copying.
    :persistent_term.put(@candles_key, List.to_tuple(symbols))

    settings = Grid.settings()
    nsym = length(symbols)

    units =
      for {sid, setting} <- settings,
          rem(sid, args.step) == 0,
          k <- 0..(nsym - 1),
          do: {sid, setting, k}

    {compute_s, results} = timed(fn -> compute(units, args.threads) end)

    {write_s, :ok} =
      timed(fn -> File.write!(args.out_file, render(units, results, symbols)) end)

    IO.puts("lang=elixir build=#{@build_label} threads=#{args.threads}")
    bars = symbols |> Enum.map(& &1.n) |> Enum.sum()

    IO.puts("symbols=#{nsym} bars=#{bars} settings=#{length(settings)} units=#{length(units)}")

    IO.puts(summary(results))

    IO.puts(
      "load_s=#{seconds(load_s)} compute_s=#{seconds(compute_s)} write_s=#{seconds(write_s)}"
    )
  end

  defp load!(dir) do
    case Loader.load_dir(dir) do
      {:ok, symbols} -> symbols
      {:error, msg} -> halt(1, "error: #{msg}")
    end
  end

  @doc """
  Runs the units: on the calling process when `threads == 1`, otherwise on at
  most `threads` concurrent processes. Results come back in unit order.
  """
  @spec compute([tuple()], pos_integer()) :: [tuple()]
  def compute(units, 1), do: Enum.map(units, &run_unit/1)

  def compute(units, threads) do
    units
    |> Task.async_stream(&run_unit/1, max_concurrency: threads, ordered: true, timeout: :infinity)
    |> Enum.map(fn {:ok, result} -> result end)
  end

  defp run_unit({_sid, setting, k}) do
    symbol = :persistent_term.get(@candles_key) |> elem(k)
    Simulation.run(symbol, setting)
  end

  defp render(units, results, symbols) do
    names = symbols |> Enum.map(& &1.name) |> List.to_tuple()

    lines =
      Enum.zip_with(units, results, fn {sid, setting, k}, {trades, wins, net, hash} ->
        fields = Enum.map(Grid.fields(), &Integer.to_string(Map.fetch!(setting, &1)))

        [
          Enum.intersperse([Integer.to_string(sid), elem(names, k) | fields], ","),
          ",#{trades},#{wins},#{Format.fixed6(net)},#{Format.float_bits(net)},#{Format.hex16(hash)}\n"
        ]
      end)

    [@header | lines]
  end

  @doc "The comparison line of stdout, over the results in unit order."
  @spec summary([tuple()]) :: String.t()
  def summary(results) do
    {trades, wins, net, hash} =
      Enum.reduce(results, {0, 0, 0.0, Fnv.offset()}, fn {t, w, n, h}, {ta, wa, na, ha} ->
        {ta + t, wa + w, na + n, Fnv.u64(ha, h)}
      end)

    "trades=#{trades} wins=#{wins} net_bps=#{Format.fixed6(net)} " <>
      "net_bits=#{Format.float_bits(net)} hash=#{Format.hex16(hash)}"
  end

  defp timed(fun) do
    start = System.monotonic_time()
    result = fun.()
    {System.monotonic_time() - start, result}
  end

  defp seconds(native) do
    native
    |> System.convert_time_unit(:native, :microsecond)
    |> Kernel./(1_000_000)
    |> :erlang.float_to_binary(decimals: 3)
  end

  defp halt(code, message) do
    IO.puts(:stderr, message)
    System.halt(code)
  end
end
