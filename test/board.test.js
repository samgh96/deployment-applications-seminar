import assert from "node:assert/strict";
import { after, before, beforeEach, test } from "node:test";
import { Redis } from "ioredis";
import { EVENTS_CHANNEL } from "../server/board.js";
import { startServer, TEST_REDIS_URL, uniqueBoard } from "./helpers.js";

let app, board, events, sub;

before(async () => {
  app = await startServer();
  sub = new Redis(TEST_REDIS_URL);
  sub.on("message", (_ch, raw) => events.push(JSON.parse(raw)));
  await sub.subscribe(EVENTS_CHANNEL);
});
after(async () => {
  sub.disconnect();
  await app.stop();
});
beforeEach(() => {
  board = uniqueBoard("test");
  events = [];
});

const nextEvents = (count) =>
  new Promise((resolve, reject) => {
    const deadline = Date.now() + 2000;
    const check = () => {
      const mine = events.filter((e) => e.board === board);
      if (mine.length >= count) return resolve(mine);
      if (Date.now() > deadline) return reject(new Error("timed out waiting for events"));
      setTimeout(check, 10);
    };
    check();
  });

test("addScore accumulates points and ranks players", async (t) => {
  t.after(() => app.board.deleteBoard(board));
  assert.deepEqual(await app.board.addScore(board, "alice", 10), { player: "alice", score: 10, rank: 1 });
  assert.deepEqual(await app.board.addScore(board, "bob", 25), { player: "bob", score: 25, rank: 1 });
  assert.deepEqual(await app.board.addScore(board, "alice", 20), { player: "alice", score: 30, rank: 1 });

  const top = await app.board.top(board);
  assert.equal(top.total_players, 2);
  assert.deepEqual(top.entries, [
    { rank: 1, player: "alice", score: 30 },
    { rank: 2, player: "bob", score: 25 },
  ]);
});

test("mutations are published", async () => {
  await app.board.addScore(board, "alice", 5);
  await app.board.removePlayer(board, "alice");
  const [updated, removed] = await nextEvents(2);
  assert.deepEqual(updated, {
    board,
    type: "score_updated",
    payload: { board, player: "alice", score: 5, rank: 1 },
  });
  assert.deepEqual(removed, { board, type: "player_removed", payload: { board, player: "alice" } });
});

test("setScore creates then updates", async (t) => {
  t.after(() => app.board.deleteBoard(board));
  assert.equal((await app.board.setScore(board, "carol", 100)).created, true);
  const { created, entry } = await app.board.setScore(board, "carol", 42);
  assert.equal(created, false);
  assert.equal(entry.score, 42);
  assert.deepEqual(await app.board.getPlayer(board, "carol"), { player: "carol", score: 42, rank: 1 });
});

test("pagination", async (t) => {
  t.after(() => app.board.deleteBoard(board));
  for (const [p, s] of [["a", 1], ["b", 2], ["c", 3], ["d", 4]]) await app.board.setScore(board, p, s);
  const { entries } = await app.board.top(board, { limit: 2, offset: 2 });
  assert.deepEqual(entries, [
    { rank: 3, player: "b", score: 2 },
    { rank: 4, player: "a", score: 1 },
  ]);
});

test("missing players and invalid input", async () => {
  const code = (code) => (err) => err.code === code;
  await assert.rejects(app.board.getPlayer(board, "nobody"), code("not_found"));
  await assert.rejects(app.board.removePlayer(board, "nobody"), code("not_found"));
  await assert.rejects(app.board.addScore(board, "bad name!", 1), code("invalid_player"));
  await assert.rejects(app.board.top("no spaces allowed"), code("invalid_board"));
  await assert.rejects(app.board.addScore(board, "alice", 1.5), code("invalid_score"));
  await assert.rejects(app.board.addScore(board, "alice", 2 ** 53), code("invalid_score"));
});
