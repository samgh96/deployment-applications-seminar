import Config

# Compile-time production settings. Anything read from the environment
# (ports, REDIS_URL, ALLOWED_ORIGINS) belongs in config/runtime.exs.
config :logger, level: :info
