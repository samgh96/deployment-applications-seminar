defmodule LeaderboardWeb.ApiTest do
  use ExUnit.Case, async: true

  import Plug.Conn
  import Phoenix.ConnTest

  @endpoint LeaderboardWeb.Endpoint

  setup do
    board = "api_#{System.unique_integer([:positive])}"
    on_exit(fn -> Leaderboard.Board.delete_board(board) end)
    %{conn: put_req_header(build_conn(), "accept", "application/json"), board: board}
  end

  test "add scores and read the leaderboard", %{conn: conn, board: board} do
    conn1 = post(conn, "/api/leaderboards/#{board}/scores", %{player: "alice", points: 50})

    assert %{"data" => %{"player" => "alice", "score" => 50, "rank" => 1}} =
             json_response(conn1, 200)

    post(conn, "/api/leaderboards/#{board}/scores", %{player: "bob", points: 70})

    conn2 = get(conn, "/api/leaderboards/#{board}")

    assert %{"data" => %{"total_players" => 2, "entries" => [first, second]}} =
             json_response(conn2, 200)

    assert first["player"] == "bob"
    assert second["player"] == "alice"
  end

  test "player CRUD", %{conn: conn, board: board} do
    assert json_response(put(conn, "/api/leaderboards/#{board}/players/zoe", %{score: 9}), 201)
    assert json_response(put(conn, "/api/leaderboards/#{board}/players/zoe", %{score: 12}), 200)

    assert %{"data" => %{"score" => 12}} =
             json_response(get(conn, "/api/leaderboards/#{board}/players/zoe"), 200)

    assert response(delete(conn, "/api/leaderboards/#{board}/players/zoe"), 204)
    assert json_response(get(conn, "/api/leaderboards/#{board}/players/zoe"), 404)
  end

  test "validation errors", %{conn: conn, board: board} do
    assert %{"errors" => _} =
             json_response(post(conn, "/api/leaderboards/#{board}/scores", %{player: "a"}), 400)

    assert %{"errors" => _} =
             json_response(
               post(conn, "/api/leaderboards/#{board}/scores", %{player: "a", points: "x"}),
               400
             )
  end
end
