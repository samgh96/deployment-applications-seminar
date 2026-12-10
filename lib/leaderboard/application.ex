defmodule Leaderboard.Application do
  @moduledoc false
  use Application

  @impl true
  def start(_type, _args) do
    redis = redis_opts()

    children = [
      # Phoenix.PubSub over Redis Pub/Sub: a broadcast on any replica reaches
      # the channels on every replica, with no Erlang clustering needed.
      {Phoenix.PubSub,
       name: Leaderboard.PubSub,
       adapter: Phoenix.PubSub.Redis,
       redis_opts: redis,
       redis_pool_size: 2,
       node_name: pubsub_node_name()},
      # A single named Redix connection for the leaderboard data. Redix
      # pipelines requests over one socket, which is plenty for an example.
      {Redix, Keyword.put(redis, :name, :redix)},
      LeaderboardWeb.Endpoint
    ]

    Supervisor.start_link(children, strategy: :one_for_one, name: Leaderboard.Supervisor)
  end

  @impl true
  def config_change(changed, _new, removed) do
    LeaderboardWeb.Endpoint.config_change(changed, removed)
    :ok
  end

  # REDIS_URL plus REDIS_PASSWORD (Azure's access key), which overrides any
  # password in the URL. rediss:// enables TLS with certificate checks.
  defp redis_opts do
    config = Application.fetch_env!(:leaderboard, :redis)
    opts = Redix.URI.to_start_options(Keyword.fetch!(config, :url))

    case config[:password] do
      password when password in [nil, ""] -> opts
      password -> Keyword.put(opts, :password, password)
    end
  end

  # Must be unique per replica: the adapter uses it to skip its own messages
  # when they come back from Redis. In Kubernetes the hostname is the pod name.
  defp pubsub_node_name do
    case node() do
      :nonode@nohost ->
        {:ok, host} = :inet.gethostname()
        "#{host}-#{Base.url_encode64(:crypto.strong_rand_bytes(6), padding: false)}"

      node ->
        node
    end
  end
end
