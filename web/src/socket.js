// Thin wrapper around the Phoenix JavaScript client (the `phoenix` npm
// package) for LeaderboardWeb.LeaderboardChannel. The Phoenix client
// reconnects with backoff, re-joins channels after a reconnect and sends a
// heartbeat every 30s, which also keeps idle connections from being cut by
// the Azure load balancer (4 min).
//
// Channel "leaderboard:<board>":
//   join       {limit}          reply: the current top N; then pushes start
//   add_score  {player, points} reply: the player's new entry
//   get_top    {limit, offset}  reply: a page of the board
//
// Server pushes: score_updated {board, player, score, rank},
//                player_removed {board, player}, board_cleared {board}.

import { Socket as PhoenixSocket } from "phoenix";

const SERVER_EVENTS = ["score_updated", "player_removed", "board_cleared"];

const reason = (response, fallback) => new Error(response?.reason ?? fallback);

export class Socket {
  constructor(path = "/socket") {
    this.socket = new PhoenixSocket(path);
    this.channels = new Map(); // topic -> Phoenix channel
    this.statusListeners = new Set();
    this.connected = false;

    this.socket.onOpen(() => this.setConnected(true));
    this.socket.onClose(() => this.setConnected(false));
    this.socket.onError(() => this.setConnected(false));
  }

  connect() {
    this.socket.connect();
  }

  disconnect() {
    this.socket.disconnect();
    this.setConnected(false);
  }

  onStatus(fn) {
    this.statusListeners.add(fn);
    fn(this.connected);
    return () => this.statusListeners.delete(fn);
  }

  setConnected(value) {
    if (this.connected === value) return;
    this.connected = value;
    for (const fn of this.statusListeners) fn(value);
  }

  // Sends `event` on a joined topic and resolves with the reply.
  push(topic, event, payload = {}) {
    const channel = this.channels.get(topic);
    if (!channel || !this.connected) return Promise.reject(new Error("not connected"));
    return new Promise((resolve, reject) => {
      channel
        .push(event, payload)
        .receive("ok", resolve)
        .receive("error", (response) => reject(reason(response, "request failed")))
        .receive("timeout", () => reject(new Error("request timed out")));
    });
  }

  // Joins `topic`; Phoenix re-joins after every reconnect and `onJoin` runs
  // each time. Returns a function that leaves it.
  join(topic, payload, { onJoin, onJoinError, onEvent }) {
    const channel = this.socket.channel(topic, payload);
    this.channels.set(topic, channel);
    for (const event of SERVER_EVENTS) channel.on(event, (data) => onEvent(event, data));

    channel
      .join()
      .receive("ok", onJoin)
      .receive("error", (response) => onJoinError(reason(response, "join failed")))
      .receive("timeout", () => onJoinError(new Error("join timed out")));

    return () => {
      if (this.channels.get(topic) === channel) this.channels.delete(topic);
      channel.leave();
    };
  }
}
