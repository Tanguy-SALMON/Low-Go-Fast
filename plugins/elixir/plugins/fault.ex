defmodule Plugin do
  # no pointers in the language: end the process
  def evaluate(_closes), do: System.halt(1)
end
