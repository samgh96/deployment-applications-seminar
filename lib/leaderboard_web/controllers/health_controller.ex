defmodule LeaderboardWeb.HealthController do
  use LeaderboardWeb, :controller

  def live(conn, _params), do: text(conn, "ok")

  def ready(conn, _params) do
    case Redix.command(:redix, ["PING"], timeout: 2_000) do
      {:ok, "PONG"} -> text(conn, "ok")
      _ -> conn |> put_status(:service_unavailable) |> text("redis unavailable")
    end
  end
end
