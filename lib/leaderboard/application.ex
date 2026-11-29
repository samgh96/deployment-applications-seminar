defmodule Leaderboard.Application do
  @moduledoc false
  use Application

  @impl true
  def start(_type, _args) do
    redis_url = Application.fetch_env!(:leaderboard, :redis_url)

    children = [
      {Phoenix.PubSub, name: Leaderboard.PubSub},
      # A single named Redix connection. Redix pipelines requests over one
      # socket, which is plenty for an example; see README for pooling.
      {Redix, {redis_url, [name: :redix]}},
      LeaderboardWeb.Endpoint
    ]

    Supervisor.start_link(children, strategy: :one_for_one, name: Leaderboard.Supervisor)
  end

  @impl true
  def config_change(changed, _new, removed) do
    LeaderboardWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
