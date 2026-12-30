defmodule ProcMain do
  # stand-alone form of a plugin: one line of closes in, one value out
  def main do
    case IO.read(:line) do
      line when is_binary(line) ->
        line |> String.split() |> Enum.map(&String.to_float/1) |> Plugin.evaluate() |> IO.puts()
        main()

      _ ->
        :ok
    end
  end
end
