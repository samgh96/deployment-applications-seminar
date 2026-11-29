defmodule Leaderboard.BoardTest do
  use ExUnit.Case, async: true

  alias Leaderboard.Board

  setup do
    board = "test_#{System.unique_integer([:positive])}"
    Phoenix.PubSub.subscribe(Leaderboard.PubSub, Board.topic(board))
    on_exit(fn -> Board.delete_board(board) end)
    %{board: board}
  end

  test "add_score accumulates points and ranks players", %{board: board} do
    assert {:ok, %{score: 10, rank: 1}} = Board.add_score(board, "alice", 10)
    assert {:ok, %{score: 25, rank: 1}} = Board.add_score(board, "bob", 25)
    assert {:ok, %{score: 30, rank: 1}} = Board.add_score(board, "alice", 20)

    assert {:ok, %{total_players: 2, entries: entries}} = Board.top(board)

    assert [
             %{rank: 1, player: "alice", score: 30},
             %{rank: 2, player: "bob", score: 25}
           ] = entries
  end

  test "mutations are broadcast", %{board: board} do
    {:ok, _} = Board.add_score(board, "alice", 5)
    assert_receive {:leaderboard_event, "score_updated", %{player: "alice", score: 5, rank: 1}}

    :ok = Board.remove_player(board, "alice")
    assert_receive {:leaderboard_event, "player_removed", %{player: "alice"}}
  end

  test "set_score creates then updates", %{board: board} do
    assert {:ok, :created, %{score: 100}} = Board.set_score(board, "carol", 100)
    assert {:ok, :updated, %{score: 42}} = Board.set_score(board, "carol", 42)
    assert {:ok, %{score: 42, rank: 1}} = Board.get_player(board, "carol")
  end

  test "pagination", %{board: board} do
    for {p, s} <- [{"a", 1}, {"b", 2}, {"c", 3}, {"d", 4}], do: Board.set_score(board, p, s)

    assert {:ok, %{entries: [%{rank: 3, player: "b"}, %{rank: 4, player: "a"}]}} =
             Board.top(board, limit: 2, offset: 2)
  end

  test "missing players and invalid input", %{board: board} do
    assert {:error, :not_found} = Board.get_player(board, "nobody")
    assert {:error, :not_found} = Board.remove_player(board, "nobody")
    assert {:error, :invalid_player} = Board.add_score(board, "bad name!", 1)
    assert {:error, :invalid_board} = Board.top("no spaces allowed")
    assert {:error, :invalid_score} = Board.add_score(board, "alice", 1.5)
  end
end
