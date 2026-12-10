// HTTP API, health checks and the built React app.

import { existsSync } from "node:fs";
import path from "node:path";
import express from "express";
import { describe } from "./errors.js";
import * as Params from "./params.js";

export function createApp({ board, redis, staticDir }) {
  const app = express();
  app.disable("x-powered-by");

  // Probes: liveness only checks the process; readiness checks Redis too.
  app.get("/healthz", (_req, res) => res.type("text").send("ok"));
  app.get("/readyz", async (_req, res) => {
    try {
      await redis.ping();
      res.type("text").send("ok");
    } catch {
      res.status(503).type("text").send("redis unavailable");
    }
  });

  const api = express.Router();
  api.use(express.json(), express.urlencoded({ extended: false }));

  // Like Phoenix, body params override query params.
  const params = (req) => ({ ...req.query, ...(req.body ?? {}) });

  // Current state of a leaderboard (?limit=10&offset=0).
  api.get("/leaderboards/:board", async (req, res) => {
    const p = params(req);
    const leaderboard = await board.top(req.params.board, {
      limit: Params.integer(p, "limit", 10),
      offset: Params.integer(p, "offset", 0),
    });
    res.json({ data: leaderboard });
  });

  api.delete("/leaderboards/:board", async (req, res) => {
    await board.deleteBoard(req.params.board);
    res.status(204).end();
  });

  // Add points to a player's score (incremental): {"player": "alice", "points": 50}
  api.post("/leaderboards/:board/scores", async (req, res) => {
    const p = params(req);
    const player = Params.requiredString(p, "player");
    const points = Params.requiredInteger(p, "points");
    res.json({ data: await board.addScore(req.params.board, player, points) });
  });

  api.get("/leaderboards/:board/players/:player", async (req, res) => {
    res.json({ data: await board.getPlayer(req.params.board, req.params.player) });
  });

  // Set an absolute score: {"score": 1000}. 201 if the player is new.
  api.put("/leaderboards/:board/players/:player", async (req, res) => {
    const score = Params.requiredInteger(params(req), "score");
    const { created, entry } = await board.setScore(req.params.board, req.params.player, score);
    res.status(created ? 201 : 200).json({ data: entry });
  });

  api.delete("/leaderboards/:board/players/:player", async (req, res) => {
    await board.removePlayer(req.params.board, req.params.player);
    res.status(204).end();
  });

  api.use((_req, res) => res.status(404).json({ errors: { detail: "Not Found" } }));

  // Express 5 forwards rejected promises from async handlers here.
  api.use((err, _req, res, _next) => {
    if (err.type === "entity.parse.failed") {
      return res.status(400).json({ errors: { detail: "Bad Request" } });
    }
    if (err.code === "redis") console.error("Redis error:", err.message);
    else if (!err.code) console.error(err);
    const [status, detail] = describe(err);
    res.status(status).json({ errors: { detail } });
  });

  app.use("/api", api);

  // The React single-page app: "/" and "/leaderboards/:board" both serve
  // index.html and the client router picks the board from the URL.
  if (staticDir && existsSync(staticDir)) {
    app.use(express.static(staticDir, { index: false }));
    const indexHtml = path.join(staticDir, "index.html");
    app.get(["/", "/leaderboards/:board"], (_req, res) => res.sendFile(indexHtml));
  }

  app.use((_req, res) => res.status(404).type("text").send("Not Found"));

  return app;
}
