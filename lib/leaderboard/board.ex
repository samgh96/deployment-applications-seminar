defmodule Leaderboard.Board do
  @moduledoc """
  Leaderboard storage backed by a Redis sorted set (one set per board).

  Every board lives at the Redis key `lb:board:<name>`. Members are player
  names and the sorted-set score is the player's score, so Redis keeps the
  ranking for us and all reads/writes are O(log N).

  Every mutation is broadcast on `Leaderboard.PubSub` under `topic/1` as
  `{:leaderboard_event, event_type, payload}` so channels (or any other
  process) can react in real time. PubSub runs over Redis, so the broadcast
  reaches subscribers on every app replica.
  """

  alias Phoenix.PubSub

  @conn :redix
  @pubsub Leaderboard.PubSub
  @default_limit 10
  @max_limit 100
  # Redis stores scores as IEEE-754 doubles; integers are exact up to 2^53.
  @max_abs_score 9_007_199_254_740_991
  @name_regex ~r/\A[A-Za-z0-9_\-.]{1,64}\z/

  @type entry :: %{player: String.t(), score: integer(), rank: pos_integer()}
  @type error ::
          :invalid_board | :invalid_player | :invalid_score | :not_found | {:redis, String.t()}

  @doc "PubSub topic for a board. Matches the channel topic clients join."
  def topic(board), do: "leaderboard:" <> board

  defp key(board), do: "lb:board:" <> board

  # ---------------------------------------------------------------- Read

  @doc """
  Returns a page of the leaderboard, highest score first.

  Options: `:limit` (1..#{@max_limit}, default #{@default_limit}) and `:offset` (default 0).
  """
  @spec top(String.t(), keyword()) :: {:ok, map()} | {:error, error()}
  def top(board, opts \\ []) do
    limit = opts |> Keyword.get(:limit, @default_limit) |> max(1) |> min(@max_limit)
    offset = opts |> Keyword.get(:offset, 0) |> max(0)

    with :ok <- validate_name(board, :invalid_board),
         key = key(board),
         {:ok, [flat, total]} <-
           pipeline([
             # ZREVRANGE rather than `ZRANGE … REV`: Azure Cache for Redis
             # runs Redis 6.0, and the REV flag only arrived in 6.2.
             ["ZREVRANGE", key, offset, offset + limit - 1, "WITHSCORES"],
             ["ZCARD", key]
           ]) do
      entries =
        flat
        |> Enum.chunk_every(2)
        |> Enum.with_index(offset + 1)
        |> Enum.map(fn {[player, score], rank} ->
          %{rank: rank, player: player, score: parse_score(score)}
        end)

      {:ok, %{board: board, total_players: total, limit: limit, offset: offset, entries: entries}}
    end
  end

  @doc "Returns a single player's score and 1-based rank."
  @spec get_player(String.t(), String.t()) :: {:ok, entry()} | {:error, error()}
  def get_player(board, player) do
    with :ok <- validate_name(board, :invalid_board),
         :ok <- validate_name(player, :invalid_player),
         key = key(board),
         {:ok, [score, rank]} <- pipeline([["ZSCORE", key, player], ["ZREVRANK", key, player]]) do
      case score do
        nil -> {:error, :not_found}
        _ -> {:ok, %{player: player, score: parse_score(score), rank: rank + 1}}
      end
    end
  end

  # ---------------------------------------------------------------- Write

  @doc """
  Adds `points` to a player's score (creating the player if needed).
  Negative points subtract. Returns the new score and rank.
  """
  @spec add_score(String.t(), String.t(), integer()) :: {:ok, entry()} | {:error, error()}
  def add_score(board, player, points) do
    with :ok <- validate_name(board, :invalid_board),
         :ok <- validate_name(player, :invalid_player),
         :ok <- validate_score(points),
         key = key(board),
         {:ok, [new_score, rank]} <-
           transaction([["ZINCRBY", key, points, player], ["ZREVRANK", key, player]]) do
      entry = %{player: player, score: parse_score(new_score), rank: rank + 1}
      broadcast(board, "score_updated", entry)
      {:ok, entry}
    end
  end

  @doc """
  Sets a player's score to an absolute value. Returns `{:ok, :created, entry}`
  for a new player or `{:ok, :updated, entry}` for an existing one.
  """
  @spec set_score(String.t(), String.t(), integer()) ::
          {:ok, :created | :updated, entry()} | {:error, error()}
  def set_score(board, player, score) do
    with :ok <- validate_name(board, :invalid_board),
         :ok <- validate_name(player, :invalid_player),
         :ok <- validate_score(score),
         key = key(board),
         {:ok, [added, rank]} <-
           transaction([["ZADD", key, score, player], ["ZREVRANK", key, player]]) do
      entry = %{player: player, score: score, rank: rank + 1}
      broadcast(board, "score_updated", entry)
      {:ok, if(added == 1, do: :created, else: :updated), entry}
    end
  end

  @doc "Removes a player from the board."
  @spec remove_player(String.t(), String.t()) :: :ok | {:error, error()}
  def remove_player(board, player) do
    with :ok <- validate_name(board, :invalid_board),
         :ok <- validate_name(player, :invalid_player),
         {:ok, [removed]} <- pipeline([["ZREM", key(board), player]]) do
      if removed == 1 do
        broadcast(board, "player_removed", %{player: player})
        :ok
      else
        {:error, :not_found}
      end
    end
  end

  @doc "Deletes an entire board."
  @spec delete_board(String.t()) :: :ok | {:error, error()}
  def delete_board(board) do
    with :ok <- validate_name(board, :invalid_board),
         {:ok, [deleted]} <- pipeline([["DEL", key(board)]]) do
      if deleted == 1 do
        broadcast(board, "board_cleared", %{})
        :ok
      else
        {:error, :not_found}
      end
    end
  end

  # ---------------------------------------------------------------- Helpers

  defp broadcast(board, type, payload) do
    PubSub.broadcast(
      @pubsub,
      topic(board),
      {:leaderboard_event, type, Map.put(payload, :board, board)}
    )
  end

  defp pipeline(commands), do: run(&Redix.pipeline/2, commands)

  # MULTI/EXEC so the write and the rank read see the same snapshot.
  defp transaction(commands), do: run(&Redix.transaction_pipeline/2, commands)

  defp run(fun, commands) do
    commands = Enum.map(commands, fn cmd -> Enum.map(cmd, &to_string/1) end)

    case fun.(@conn, commands) do
      {:ok, results} ->
        case Enum.find(results, &match?(%Redix.Error{}, &1)) do
          nil -> {:ok, results}
          %Redix.Error{message: message} -> {:error, {:redis, message}}
        end

      {:error, %Redix.ConnectionError{reason: reason}} ->
        {:error, {:redis, "connection error: #{inspect(reason)}"}}

      {:error, other} ->
        {:error, {:redis, inspect(other)}}
    end
  end

  defp validate_name(value, error) when is_binary(value) do
    if Regex.match?(@name_regex, value), do: :ok, else: {:error, error}
  end

  defp validate_name(_value, error), do: {:error, error}

  defp validate_score(score) when is_integer(score) and abs(score) <= @max_abs_score, do: :ok
  defp validate_score(_score), do: {:error, :invalid_score}

  # Redis returns scores as strings, e.g. "1500".
  defp parse_score(value) when is_binary(value) do
    case Integer.parse(value) do
      {int, ""} -> int
      _ -> value |> Float.parse() |> elem(0)
    end
  end
end
