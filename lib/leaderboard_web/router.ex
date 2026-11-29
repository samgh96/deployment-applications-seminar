defmodule LeaderboardWeb.Router do
  use LeaderboardWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {LeaderboardWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  # Web UI: "/" shows the "global" board, "/leaderboards/:board" any other.
  scope "/", LeaderboardWeb do
    pipe_through :browser

    live "/", LeaderboardLive
    live "/leaderboards/:board", LeaderboardLive
  end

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
end
