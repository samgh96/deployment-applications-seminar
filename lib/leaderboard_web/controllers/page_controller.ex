defmodule LeaderboardWeb.PageController do
  use LeaderboardWeb, :controller

  # Serves the React app's index.html (built by `npm run build`).
  def index(conn, _params) do
    path = Application.app_dir(:leaderboard, "priv/static/index.html")

    if File.exists?(path) do
      conn
      |> put_resp_content_type("text/html")
      |> send_file(200, path)
    else
      conn
      |> put_status(:not_found)
      |> text("Frontend not built: run `npm run build`, or `npm run dev` for development.")
    end
  end
end
