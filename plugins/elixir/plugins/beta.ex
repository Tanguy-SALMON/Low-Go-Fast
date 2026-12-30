defmodule Plugin do
  def evaluate(closes), do: Enum.max(closes)
end
