import Config

# The React app is served by Vite on :5173 in development (`npm run dev`),
# which proxies /api and /socket here.
config :leaderboard, LeaderboardWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4000],
  code_reloader: true,
  debug_errors: true

config :logger, :console, format: "[$level] $message\n"
config :phoenix, :stacktrace_depth, 20
config :phoenix, :plug_init_mode, :runtime
