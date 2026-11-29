defmodule LeaderboardWeb.UserSocket do
  use Phoenix.Socket

  channel "leaderboard:*", LeaderboardWeb.LeaderboardChannel

  # Anonymous sockets for the example. Verify a token here in a real app.
  @impl true
  def connect(_params, socket, _connect_info), do: {:ok, socket}

  @impl true
  def id(_socket), do: nil
end
