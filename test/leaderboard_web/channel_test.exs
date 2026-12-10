defmodule LeaderboardWeb.LeaderboardChannelTest do
  use ExUnit.Case, async: true

  import Phoenix.ChannelTest

  alias Leaderboard.Board

  @endpoint LeaderboardWeb.Endpoint

  setup do
    board = "chan_#{System.unique_integer([:positive])}"
    on_exit(fn -> Board.delete_board(board) end)

    {:ok, :created, _} = Board.set_score(board, "alice", 10)
    {:ok, socket} = connect(LeaderboardWeb.UserSocket, %{})
    %{socket: socket, board: board}
  end

  test "join replies with the current top N", %{socket: socket, board: board} do
    assert {:ok, %{total_players: 1, entries: [%{player: "alice", score: 10, rank: 1}]}, _} =
             subscribe_and_join(socket, "leaderboard:" <> board, %{"limit" => 5})
  end

  test "join rejects invalid board names", %{socket: socket} do
    assert {:error, %{reason: "board name" <> _}} =
             subscribe_and_join(socket, "leaderboard:bad name!", %{})
  end

  test "add_score replies and pushes score_updated", %{socket: socket, board: board} do
    {:ok, _, socket} = subscribe_and_join(socket, "leaderboard:" <> board, %{})

    ref = push(socket, "add_score", %{"player" => "bob", "points" => "25"})
    assert_reply ref, :ok, %{player: "bob", score: 25, rank: 1}
    assert_push "score_updated", %{board: ^board, player: "bob", score: 25, rank: 1}
  end

  test "changes made through the API are pushed", %{socket: socket, board: board} do
    {:ok, _, _socket} = subscribe_and_join(socket, "leaderboard:" <> board, %{})

    :ok = Board.remove_player(board, "alice")
    assert_push "player_removed", %{board: ^board, player: "alice"}

    {:ok, _} = Board.add_score(board, "carol", 1)
    :ok = Board.delete_board(board)
    assert_push "board_cleared", %{board: ^board}
  end

  test "get_top pages and validates", %{socket: socket, board: board} do
    {:ok, _, socket} = subscribe_and_join(socket, "leaderboard:" <> board, %{})

    ref = push(socket, "get_top", %{"limit" => 1, "offset" => 0})
    assert_reply ref, :ok, %{limit: 1, entries: [%{player: "alice"}]}

    ref = push(socket, "add_score", %{"player" => "bob"})
    assert_reply ref, :error, %{reason: "missing parameter: points"}
  end
end
