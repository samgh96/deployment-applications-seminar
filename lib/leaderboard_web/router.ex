defmodule LeaderboardWeb.Router do
  use LeaderboardWeb, :router

  pipeline :api do
    plug :accepts, ["json"]
  end

  pipeline :browser do
    plug :accepts, ["html"]
    plug :put_secure_browser_headers
  end

  # Probes: liveness only checks the process; readiness checks Redis too.
  get "/healthz", LeaderboardWeb.HealthController, :live
  get "/readyz", LeaderboardWeb.HealthController, :ready

  scope "/api", LeaderboardWeb do
    pipe_through :api

    # Current state of a leaderboard (?limit=10&offset=0) and deleting a board
    get "/leaderboards/:board", LeaderboardController, :show
    delete "/leaderboards/:board", LeaderboardController, :delete

    # Add points to a player's score (incremental)
    post "/leaderboards/:board/scores", ScoreController, :create

    # Per-player CRUD
    get "/leaderboards/:board/players/:player", ScoreController, :show
    put "/leaderboards/:board/players/:player", ScoreController, :update
    delete "/leaderboards/:board/players/:player", ScoreController, :delete
  end

  # The React single-page app: "/" and "/leaderboards/:board" both serve
  # index.html and the client picks the board from the URL.
  scope "/", LeaderboardWeb do
    pipe_through :browser

    get "/", PageController, :index
    get "/leaderboards/:board", PageController, :index
  end
end
