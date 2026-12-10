// Real-time leaderboard updates over WebSocket (replaces Phoenix Channels).
//
// Connect to ws://host/socket and exchange JSON frames:
//
//   client → server   {"ref": 1, "topic": "leaderboard:global", "event": "join", "payload": {"limit": 10}}
//   server → client   {"ref": 1, "topic": "leaderboard:global", "event": "reply", "status": "ok", "response": {...}}
//   server → client   {"topic": "leaderboard:global", "event": "score_updated", "payload": {...}}
//
// Client events (each gets a reply with the same ref):
//   join       {limit}          reply: the current top N; then pushes start
//   leave      {}
//   add_score  {player, points} reply: the player's new entry
//   get_top    {limit, offset}  reply: a page of the board
//
// Server pushes: score_updated {board, player, score, rank},
//                player_removed {board, player}, board_cleared {board}.
//
// Mutations are published on a Redis channel by board.js, and every replica
// subscribes to it, so a change made on any pod reaches clients on all pods.

import { WebSocketServer } from "ws";
import { EVENTS_CHANNEL } from "./board.js";
import { DomainError, message } from "./errors.js";
import * as Params from "./params.js";

const TOPIC_PREFIX = "leaderboard:";
const HEARTBEAT_MS = 30_000;

export async function attachRealtime({ server, board, subscriber, allowedOrigins = [] }) {
  // topic -> Set<WebSocket> of local clients that joined it.
  const subscriptions = new Map();

  const wss = new WebSocketServer({
    server,
    path: "/socket",
    maxPayload: 64 * 1024,
    // Browsers always send Origin; reject other sites when a list is set.
    verifyClient: ({ origin }) =>
      allowedOrigins.length === 0 || !origin || allowedOrigins.includes(origin),
  });

  subscriber.on("message", (channel, raw) => {
    if (channel !== EVENTS_CHANNEL) return;
    let event;
    try {
      event = JSON.parse(raw);
    } catch {
      return;
    }
    const topic = TOPIC_PREFIX + event.board;
    const frame = JSON.stringify({ topic, event: event.type, payload: event.payload });
    for (const ws of subscriptions.get(topic) ?? []) {
      if (ws.readyState === ws.OPEN) ws.send(frame);
    }
  });
  await subscriber.subscribe(EVENTS_CHANNEL);

  function join(ws, topic) {
    if (!subscriptions.has(topic)) subscriptions.set(topic, new Set());
    subscriptions.get(topic).add(ws);
    ws.topics.add(topic);
  }

  function leave(ws, topic) {
    const set = subscriptions.get(topic);
    set?.delete(ws);
    if (set?.size === 0) subscriptions.delete(topic);
    ws.topics.delete(topic);
  }

  async function handle(ws, { topic, event, payload = {} }) {
    if (typeof topic !== "string" || !topic.startsWith(TOPIC_PREFIX)) {
      throw new DomainError("bad_param", "topic");
    }
    const boardName = topic.slice(TOPIC_PREFIX.length);

    if (event === "join") {
      const leaderboard = await board.top(boardName, { limit: Params.integer(payload, "limit", 10) });
      join(ws, topic);
      return leaderboard;
    }
    if (event === "leave") {
      leave(ws, topic);
      return {};
    }
    if (!ws.topics.has(topic)) throw new DomainError("bad_param", "topic (join it first)");

    if (event === "add_score") {
      const player = Params.requiredString(payload, "player");
      const points = Params.requiredInteger(payload, "points");
      return board.addScore(boardName, player, points);
    }
    if (event === "get_top") {
      return board.top(boardName, {
        limit: Params.integer(payload, "limit", 10),
        offset: Params.integer(payload, "offset", 0),
      });
    }
    throw new DomainError("bad_param", "event");
  }

  wss.on("connection", (ws) => {
    ws.topics = new Set();
    ws.isAlive = true;
    ws.on("pong", () => (ws.isAlive = true));

    ws.on("message", async (data) => {
      let msg;
      try {
        msg = JSON.parse(data);
      } catch {
        return ws.close(1003, "invalid JSON");
      }
      const reply = { ref: msg.ref ?? null, topic: msg.topic, event: "reply" };
      try {
        reply.response = await handle(ws, msg);
        reply.status = "ok";
      } catch (err) {
        if (err.code === "redis") console.error("Redis error:", err.message);
        else if (!err.code) console.error(err);
        reply.status = "error";
        reply.response = { reason: message(err) };
      }
      if (ws.readyState === ws.OPEN) ws.send(JSON.stringify(reply));
    });

    ws.on("close", () => {
      for (const topic of [...ws.topics]) leave(ws, topic);
    });
  });

  // Drop connections that stopped answering pings. The traffic also keeps
  // idle connections from being cut by the Azure load balancer (4 min).
  const heartbeat = setInterval(() => {
    for (const ws of wss.clients) {
      if (!ws.isAlive) {
        ws.terminate();
        continue;
      }
      ws.isAlive = false;
      ws.ping();
    }
  }, HEARTBEAT_MS);

  wss.on("close", () => clearInterval(heartbeat));
  return wss;
}
