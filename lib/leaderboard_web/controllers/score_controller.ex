defmodule LeaderboardWeb.ScoreController do
  use LeaderboardWeb, :controller

  alias Leaderboard.Board
  alias LeaderboardWeb.Params

  action_fallback LeaderboardWeb.FallbackController

  # POST /api/leaderboards/:board/scores  {"player": "alice", "points": 50}
  def create(conn, %{"board" => board} = params) do
    with {:ok, player} <- Params.required_string(params, "player"),
         {:ok, points} <- Params.required_integer(params, "points"),
         {:ok, entry} <- Board.add_score(board, player, points) do
      render(conn, :show, entry: entry)
    end
  end

  # GET /api/leaderboards/:board/players/:player
  def show(conn, %{"board" => board, "player" => player}) do
    with {:ok, entry} <- Board.get_player(board, player) do
      render(conn, :show, entry: entry)
    end
  end

  # PUT /api/leaderboards/:board/players/:player  {"score": 1000}
  def update(conn, %{"board" => board, "player" => player} = params) do
    with {:ok, score} <- Params.required_integer(params, "score"),
         {:ok, result, entry} <- Board.set_score(board, player, score) do
      status = if result == :created, do: :created, else: :ok

      conn
      |> put_status(status)
      |> render(:show, entry: entry)
    end
  end

  # DELETE /api/leaderboards/:board/players/:player
  def delete(conn, %{"board" => board, "player" => player}) do
    with :ok <- Board.remove_player(board, player) do
      send_resp(conn, :no_content, "")
    end
  end
end
