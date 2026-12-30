defmodule Plugin do
  def evaluate(closes), do: Enum.sum(closes) / length(closes)
end
