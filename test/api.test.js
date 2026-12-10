import assert from "node:assert/strict";
import { after, afterEach, before, beforeEach, test } from "node:test";
import { startServer, uniqueBoard } from "./helpers.js";

let app, board;

before(async () => (app = await startServer()));
after(() => app.stop());
beforeEach(() => (board = uniqueBoard("api")));
afterEach(() => app.board.deleteBoard(board).catch(() => {}));

async function request(method, path, body) {
  const res = await fetch(app.url + path, {
    method,
    headers: { accept: "application/json", ...(body && { "content-type": "application/json" }) },
    body: body && JSON.stringify(body),
  });
  const text = await res.text();
  return { status: res.status, json: text ? JSON.parse(text) : null };
}

test("add scores and read the leaderboard", async () => {
  const res = await request("POST", `/api/leaderboards/${board}/scores`, { player: "alice", points: 50 });
  assert.equal(res.status, 200);
  assert.deepEqual(res.json, { data: { player: "alice", score: 50, rank: 1 } });

  await request("POST", `/api/leaderboards/${board}/scores`, { player: "bob", points: 70 });

  const { status, json } = await request("GET", `/api/leaderboards/${board}`);
  assert.equal(status, 200);
  assert.equal(json.data.total_players, 2);
  assert.deepEqual(json.data.entries.map((e) => e.player), ["bob", "alice"]);
});

test("player CRUD", async () => {
  const path = `/api/leaderboards/${board}/players/zoe`;
  assert.equal((await request("PUT", path, { score: 9 })).status, 201);
  assert.equal((await request("PUT", path, { score: 12 })).status, 200);

  const got = await request("GET", path);
  assert.equal(got.status, 200);
  assert.equal(got.json.data.score, 12);

  assert.equal((await request("DELETE", path)).status, 204);
  assert.equal((await request("GET", path)).status, 404);
});

test("validation errors", async () => {
  const scores = `/api/leaderboards/${board}/scores`;
  const missing = await request("POST", scores, { player: "a" });
  assert.equal(missing.status, 400);
  assert.deepEqual(missing.json, { errors: { detail: "missing parameter: points" } });

  assert.equal((await request("POST", scores, { player: "a", points: "x" })).status, 400);
  assert.equal((await request("POST", scores, { player: "bad name!", points: 1 })).status, 422);
  assert.equal((await request("GET", `/api/leaderboards/${board}?limit=abc`)).status, 400);
  assert.equal((await request("DELETE", `/api/leaderboards/${board}`)).status, 404);
  assert.equal((await request("GET", "/api/nope")).status, 404);
});

test("health checks", async () => {
  assert.equal((await fetch(`${app.url}/healthz`)).status, 200);
  assert.equal((await fetch(`${app.url}/readyz`)).status, 200);
});
