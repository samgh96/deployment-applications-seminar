defmodule LeaderboardWeb.LeaderboardLive do
  @moduledoc """
  Live view of one leaderboard. It subscribes to the same PubSub topic the
  channel uses, so changes made through the JSON API, the channel, or this
  page show up for every open browser immediately.
  """
  use LeaderboardWeb, :live_view

  alias Leaderboard.Board
  alias LeaderboardWeb.{Errors, Params}

  @limit 25

  @impl true
  def mount(params, _session, socket) do
    board = Map.get(params, "board", "global")

    # mount/3 runs twice: once for the static HTML render, then again when
    # the websocket connects. Only the connected process should subscribe.
    if connected?(socket) do
      Phoenix.PubSub.subscribe(Leaderboard.PubSub, Board.topic(board))
    end

    socket =
      socket
      |> assign(
        board: board,
        page_title: board,
        last_player: nil,
        version: 0,
        form_error: nil,
        form: to_form(%{"player" => "", "points" => "10"})
      )
      |> load_board()

    {:ok, socket}
  end

  @impl true
  def handle_info({:leaderboard_event, _type, payload}, socket) do
    socket =
      socket
      |> load_board()
      |> assign(last_player: Map.get(payload, :player), version: socket.assigns.version + 1)

    {:noreply, socket}
  end

  @impl true
  def handle_event("add_score", %{"player" => player, "points" => points} = params, socket) do
    form = to_form(params)

    with {:ok, points} <- Params.required_integer(%{"points" => String.trim(points)}, "points"),
         {:ok, _entry} <- Board.add_score(socket.assigns.board, String.trim(player), points) do
      # No need to reload here: the broadcast comes back via handle_info/2.
      {:noreply, assign(socket, form: form, form_error: nil)}
    else
      {:error, reason} -> {:noreply, assign(socket, form: form, form_error: Errors.message(reason))}
    end
  end

  def handle_event("remove", %{"player" => player}, socket) do
    _ = Board.remove_player(socket.assigns.board, player)
    {:noreply, socket}
  end

  def handle_event("switch_board", %{"board" => board}, socket) do
    {:noreply, push_navigate(socket, to: "/leaderboards/" <> URI.encode_www_form(String.trim(board)))}
  end

  defp load_board(socket) do
    case Board.top(socket.assigns.board, limit: @limit) do
      {:ok, leaderboard} -> assign(socket, leaderboard: leaderboard, error: nil)
      {:error, reason} -> assign(socket, leaderboard: nil, error: Errors.message(reason))
    end
  end

  # A row's DOM id includes a version number while it is the most recently
  # changed player, so LiveView replaces the element and the CSS highlight
  # animation plays again on every update.
  defp row_id(player, last_player, version) do
    if player == last_player, do: "row-#{player}-#{version}", else: "row-#{player}"
  end

  @impl true
  def render(assigns) do
    ~H"""
    <main class="wrap">
      <header class="top">
        <div>
          <p class="eyebrow"><span class="live-dot"></span> Live leaderboard</p>
          <h1>{@board}</h1>
        </div>
        <form phx-submit="switch_board" class="switch">
          <input name="board" value={@board} aria-label="Board name" autocomplete="off" />
          <button type="submit">Open</button>
        </form>
      </header>

      <p :if={@error} class="error">{@error}</p>

      <section :if={@leaderboard} class="card">
        <p class="meta">
          {@leaderboard.total_players} {if @leaderboard.total_players == 1, do: "player", else: "players"}
          <span :if={@leaderboard.total_players > length(@leaderboard.entries)}>
            · showing top {length(@leaderboard.entries)}
          </span>
        </p>

        <p :if={@leaderboard.entries == []} class="empty">
          No scores yet. Add one below, or POST to /api/leaderboards/{@board}/scores.
        </p>

        <ol :if={@leaderboard.entries != []} class="rows">
          <li
            :for={entry <- @leaderboard.entries}
            id={row_id(entry.player, @last_player, @version)}
            class={[
              "row",
              entry.rank <= 3 && "podium-#{entry.rank}",
              entry.player == @last_player && "flash"
            ]}
          >
            <span class="rank">{entry.rank}</span>
            <span class="player">{entry.player}</span>
            <span class="score">{entry.score}</span>
            <button
              type="button"
              class="remove"
              phx-click="remove"
              phx-value-player={entry.player}
              data-confirm={"Remove #{entry.player}?"}
              aria-label={"Remove #{entry.player}"}
            >
              ×
            </button>
          </li>
        </ol>
      </section>

      <section :if={@leaderboard} class="card">
        <h2>Add points</h2>
        <.form for={@form} phx-submit="add_score" class="add">
          <input
            name="player"
            value={@form[:player].value}
            placeholder="Player"
            aria-label="Player"
            autocomplete="off"
            required
          />
          <input name="points" type="number" value={@form[:points].value} aria-label="Points" required />
          <button type="submit">Add</button>
        </.form>
        <p :if={@form_error} class="error">{@form_error}</p>
        <p class="hint">Open this page in two tabs, or run scripts/api_test.sh with KEEP=1, to watch updates arrive.</p>
      </section>
    </main>
    """
  end
end
