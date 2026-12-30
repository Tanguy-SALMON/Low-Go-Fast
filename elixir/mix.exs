defmodule Backtest.MixProject do
  use Mix.Project

  def project do
    [
      app: :backtest,
      version: "0.1.0",
      elixir: "~> 1.20",
      start_permanent: Mix.env() == :prod,
      deps: []
    ]
  end

  def application do
    [extra_applications: []]
  end
end
