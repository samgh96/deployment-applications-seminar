defmodule LeaderboardWeb.LeaderboardChannel do
  @moduledoc """
  Real-time leaderboard updates.

  Join `"leaderboard:<board>"` (optionally with `%{"limit" => n}`) and the
  join reply contains the current top N. Afterwards the server pushes:

    * `"score_updated"`  – `%{board, player, score, rank}`
    * `"player_removed"` – `%{board, player}`
    * `"board_cleared"`  – `%{board}`

  Clients can also send `"add_score"` (`%{"player", "points"}`) and
  `"get_top"` (`%{"limit", "offset"}`) over the socket.
  """
  use LeaderboardWeb, :channel

  alias Leaderboard.Board
  alias LeaderboardWeb.{Errors, Params}

  @impl true
  def join("leaderboard:" <> board, params, socket) do
    with {:ok, limit} <- Params.integer(params, "limit", 10),
         {:ok, leaderboard} <- Board.top(board, limit: limit) do
      {:ok, leaderboard, assign(socket, :board, board)}
    else
      {:error, reason} -> {:error, %{reason: Errors.message(reason)}}
    end
  end

  @impl true
  def handle_in("add_score", payload, socket) do
    with {:ok, player} <- Params.required_string(payload, "player"),
         {:ok, points} <- Params.required_integer(payload, "points"),
         {:ok, entry} <- Board.add_score(socket.assigns.board, player, points) do
      {:reply, {:ok, entry}, socket}
    else
      {:error, reason} -> {:reply, {:error, %{reason: Errors.message(reason)}}, socket}
    end
  end

  def handle_in("get_top", payload, socket) do
    with {:ok, limit} <- Params.integer(payload, "limit", 10),
         {:ok, offset} <- Params.integer(payload, "offset", 0),
         {:ok, leaderboard} <- Board.top(socket.assigns.board, limit: limit, offset: offset) do
      {:reply, {:ok, leaderboard}, socket}
    else
      {:error, reason} -> {:reply, {:error, %{reason: Errors.message(reason)}}, socket}
    end
  end

  # Events broadcast by Leaderboard.Board on this channel's topic.
  @impl true
  def handle_info({:leaderboard_event, type, payload}, socket) do
    push(socket, type, payload)
    {:noreply, socket}
  end
end
