import Config

config :leaderboard, LeaderboardWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4000],
  check_origin: false,
  code_reloader: true,
  debug_errors: true,
  secret_key_base: "dev-only-secret-WFb3b9tL7xQmZk2pR8vY4nH6sJ1cD5gA0eU3iO9wT2qL8mN4bV7xC6zK1fG5hJ0p",
  watchers: []

config :logger, :console, format: "[$level] $message\n"
config :phoenix, :stacktrace_depth, 20
config :phoenix, :plug_init_mode, :runtime
