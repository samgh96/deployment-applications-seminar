defmodule Leaderboard.PubSubTest do
  # Phoenix.PubSub runs over Redis so that every app replica sees every board
  # event. Another replica can't run in this VM (it would need the same
  # registered name), so this test plays its part directly on Redis.
  use ExUnit.Case, async: false

  alias Leaderboard.Board

  setup do
    redis_url = Application.fetch_env!(:leaderboard, :redis)[:url]
    {:ok, pubsub} = Redix.PubSub.start_link(redis_url)
    {:ok, ref} = Redix.PubSub.psubscribe(pubsub, "phx:*", self())
    assert_receive {:redix_pubsub, ^pubsub, ^ref, :psubscribed, _}

    board = "replica_#{System.unique_integer([:positive])}"
    on_exit(fn -> Board.delete_board(board) end)
    %{pubsub: pubsub, board: board, redis_url: redis_url}
  end

  test "board events are published to Redis for the other replicas", %{board: board} do
    {:ok, _} = Board.add_score(board, "alice", 1)
    topic = Board.topic(board)

    assert_receive {:redix_pubsub, _, _, :pmessage, %{payload: payload}}

    assert {_vsn, :except, _our_node, ^topic,
            {:leaderboard_event, "score_updated", %{player: "alice"}},
            _dispatcher} =
             :erlang.binary_to_term(payload)
  end

  test "events published by another replica reach local subscribers", ctx do
    # Learn the channel and message format from one of our own broadcasts.
    {:ok, _} = Board.add_score(ctx.board, "alice", 1)
    assert_receive {:redix_pubsub, _, _, :pmessage, %{channel: channel, payload: payload}}
    {vsn, :except, _our_node, topic, _message, dispatcher} = :erlang.binary_to_term(payload)

    :ok = Phoenix.PubSub.subscribe(Leaderboard.PubSub, topic)
    event = {:leaderboard_event, "player_removed", %{board: ctx.board, player: "bob"}}
    remote = {vsn, :except, "other-replica", topic, event, dispatcher}

    {:ok, conn} = Redix.start_link(ctx.redis_url)
    {:ok, _} = Redix.command(conn, ["PUBLISH", channel, :erlang.term_to_binary(remote)])

    assert_receive ^event
  end
end
