defmodule Leaderboard.MixProject do
  use Mix.Project

  def project do
    [
      app: :leaderboard,
      version: "0.1.0",
      elixir: "~> 1.15",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      aliases: aliases()
    ]
  end

  def application do
    [
      mod: {Leaderboard.Application, []},
      extra_applications: [:logger, :runtime_tools]
    ]
  end

  defp deps do
    [
      {:phoenix, "~> 1.8"},
      {:phoenix_pubsub_redis, "~> 3.1"},
      {:bandit, "~> 1.15"},
      {:jason, "~> 1.4"},
      {:redix, "~> 1.5"}
    ]
  end

  # The React frontend in web/ is built by npm (see package.json); its
  # output lands in priv/static, which the endpoint serves.
  defp aliases do
    [
      setup: ["deps.get", "cmd npm install"],
      "assets.build": ["cmd npm run build"]
    ]
  end
end
