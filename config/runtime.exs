import Config

# Environment (the same in every environment, including the release):
#
#   PORT             HTTP port (default 4000)
#   REDIS_URL        redis://host:6379/0, or rediss://host:6380/0 for TLS
#                    (Azure Cache for Redis only accepts TLS, on port 6380)
#   REDIS_PASSWORD   Overrides any password in REDIS_URL (Azure access key)
#   ALLOWED_ORIGINS  Comma-separated origins allowed to open the WebSocket,
#                    e.g. http://leaderboard.example.com (default: any)
#   PHX_SERVER       Start the HTTP listener in a release (bin/server sets it)

if System.get_env("PHX_SERVER") do
  config :leaderboard, LeaderboardWeb.Endpoint, server: true
end

# Tests use Redis logical database 15 so they never touch dev data.
default_redis_url =
  if config_env() == :test, do: "redis://localhost:6379/15", else: "redis://localhost:6379/0"

config :leaderboard, :redis,
  url: System.get_env("REDIS_URL", default_redis_url),
  password: System.get_env("REDIS_PASSWORD")

allowed_origins =
  System.get_env("ALLOWED_ORIGINS", "")
  |> String.split(",", trim: true)
  |> Enum.map(&String.trim/1)

# Browsers always send Origin; reject other sites when a list is set.
config :leaderboard, LeaderboardWeb.Endpoint,
  check_origin: if(allowed_origins == [], do: false, else: allowed_origins)

if config_env() == :prod do
  config :leaderboard, LeaderboardWeb.Endpoint,
    # Listen on all interfaces (IPv6 any, which also accepts IPv4). Binding to
    # 127.0.0.1 inside a container makes the port unreachable from the host.
    http: [ip: {0, 0, 0, 0, 0, 0, 0, 0}, port: String.to_integer(System.get_env("PORT", "4000"))]
end
