import Config

config :leaderboard, LeaderboardWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "test-only-secret-Qp4Lr8Wm2Xn6Zb0Tc3Vd7Ye1Uf5Ig9Oh2Pj6Ak0Sl4Dm8Fn2Gb6Hc0Jd4Ke8Lf",
  server: false

config :logger, level: :warning
config :phoenix, :plug_init_mode, :runtime
