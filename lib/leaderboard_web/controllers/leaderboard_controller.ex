defmodule LeaderboardWeb.LeaderboardController do
  use LeaderboardWeb, :controller

  alias Leaderboard.Board
  alias LeaderboardWeb.Params

  action_fallback LeaderboardWeb.FallbackController

  # GET /api/leaderboards/:board?limit=10&offset=0
  def show(conn, %{"board" => board} = params) do
    with {:ok, limit} <- Params.integer(params, "limit", 10),
         {:ok, offset} <- Params.integer(params, "offset", 0),
         {:ok, leaderboard} <- Board.top(board, limit: limit, offset: offset) do
      render(conn, :show, leaderboard: leaderboard)
    end
  end

  # DELETE /api/leaderboards/:board
  def delete(conn, %{"board" => board}) do
    with :ok <- Board.delete_board(board) do
      send_resp(conn, :no_content, "")
    end
  end
end
