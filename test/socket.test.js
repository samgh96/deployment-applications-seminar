import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import WebSocket from "ws";
import { startServer, uniqueBoard } from "./helpers.js";

let app;
before(async () => (app = await startServer()));
after(() => app.stop());

// Minimal test client: push() resolves with the reply, events are collected.
async function connect() {
  const ws = new WebSocket(`ws://localhost:${app.port}/socket`);
  await new Promise((resolve, reject) => ws.once("open", resolve).once("error", reject));
  let ref = 0;
  const replies = new Map();
  const events = [];
  const waiters = [];
  ws.on("message", (raw) => {
    const msg = JSON.parse(raw);
    if (msg.event === "reply") replies.get(msg.ref)?.(msg);
    else {
      events.push(msg);
      waiters.splice(0).forEach((fn) => fn());
    }
  });
  return {
    ws,
    events,
    push(topic, event, payload) {
      const r = ++ref;
      ws.send(JSON.stringify({ ref: r, topic, event, payload }));
      return new Promise((resolve) => replies.set(r, resolve));
    },
    async waitForEvents(n) {
      while (events.length < n) await new Promise((resolve) => waiters.push(resolve));
      return events;
    },
  };
}

test("join, add_score, get_top and broadcasts from the HTTP API", async (t) => {
  const board = uniqueBoard("ws");
  const topic = `leaderboard:${board}`;
  t.after(() => app.board.deleteBoard(board).catch(() => {}));
  const a = await connect();
  const b = await connect();
  t.after(() => (a.ws.close(), b.ws.close()));

  const joined = await a.push(topic, "join", { limit: 5 });
  assert.equal(joined.status, "ok");
  assert.deepEqual(joined.response, { board, total_players: 0, limit: 5, offset: 0, entries: [] });
  assert.equal((await b.push(topic, "join", {})).status, "ok");

  const added = await a.push(topic, "add_score", { player: "carol", points: 15 });
  assert.deepEqual(added.response, { player: "carol", score: 15, rank: 1 });

  await fetch(`http://localhost:${app.port}/api/leaderboards/${board}/players/carol`, { method: "DELETE" });

  const events = await b.waitForEvents(2);
  assert.deepEqual(events.map((e) => [e.topic, e.event, e.payload.player]), [
    [topic, "score_updated", "carol"],
    [topic, "player_removed", "carol"],
  ]);

  const top = await a.push(topic, "get_top", { limit: 3 });
  assert.equal(top.response.total_players, 0);
});

test("errors are replied with a reason", async (t) => {
  const c = await connect();
  t.after(() => c.ws.close());

  const badBoard = await c.push("leaderboard:bad name", "join", {});
  assert.deepEqual(badBoard, {
    ref: 1,
    topic: "leaderboard:bad name",
    event: "reply",
    status: "error",
    response: { reason: "board name must be 1-64 characters of letters, digits, _ - ." },
  });

  const notJoined = await c.push("leaderboard:other", "add_score", { player: "x", points: 1 });
  assert.equal(notJoined.status, "error");

  await c.push("leaderboard:ok", "join", {});
  const missing = await c.push("leaderboard:ok", "add_score", { player: "x" });
  assert.deepEqual(missing.response, { reason: "missing parameter: points" });
});
