defmodule LeaderboardWeb.FallbackController do
  use LeaderboardWeb, :controller
  require Logger

  def call(conn, {:error, reason}) do
    if match?({:redis, _}, reason), do: Logger.error("Redis error: #{inspect(reason)}")

    {status, detail} = LeaderboardWeb.Errors.describe(reason)

    conn
    |> put_status(status)
    |> json(%{errors: %{detail: detail}})
  end
end
