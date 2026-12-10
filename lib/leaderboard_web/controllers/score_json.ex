defmodule LeaderboardWeb.ScoreJSON do
  def show(%{entry: entry}), do: %{data: entry}
end
