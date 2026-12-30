import Config

# The build label printed on stdout: `mix release` (MIX_ENV=prod) is the "light" build.
config :backtest, build_label: if(config_env() == :prod, do: "light", else: "none")
