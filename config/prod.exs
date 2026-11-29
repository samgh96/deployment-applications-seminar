import Config

# Compile-time production settings. Anything read from the environment
# (secrets, hosts, ports, REDIS_URL) belongs in config/runtime.exs.
config :logger, level: :info
