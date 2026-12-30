defmodule Plugin do
  def evaluate(closes), do: List.last(closes) - hd(closes)
end
