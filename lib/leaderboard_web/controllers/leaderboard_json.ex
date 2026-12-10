defmodule LeaderboardWeb.LeaderboardJSON do
  def show(%{leaderboard: leaderboard}), do: %{data: leaderboard}
end
