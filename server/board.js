// Leaderboard storage backed by a Redis sorted set (one set per board).
//
// Every board lives at the Redis key `lb:board:<name>`. Members are player
// names and the sorted-set score is the player's score, so Redis keeps the
// ranking for us and all reads/writes are O(log N).
//
// Every mutation is published on the Redis channel `lb:events` so that every
// app replica (see realtime.js) can push it to its own WebSocket clients.

import { DomainError } from "./errors.js";

export const EVENTS_CHANNEL = "lb:events";
export const DEFAULT_LIMIT = 10;
export const MAX_LIMIT = 100;
const NAME_RE = /^[A-Za-z0-9_\-.]{1,64}$/;

const key = (board) => `lb:board:${board}`;

export function topic(board) {
  return `leaderboard:${board}`;
}

export function createBoard(redis) {
  // ------------------------------------------------------------ Read

  async function top(board, { limit = DEFAULT_LIMIT, offset = 0 } = {}) {
    validateName(board, "invalid_board");
    limit = Math.min(Math.max(limit, 1), MAX_LIMIT);
    offset = Math.max(offset, 0);

    // ZREVRANGE rather than `ZRANGE … REV`: Azure Cache for Redis 6 is 6.0,
    // and the REV flag only arrived in 6.2.
    const [flat, total] = await pipeline([
      ["zrevrange", key(board), offset, offset + limit - 1, "WITHSCORES"],
      ["zcard", key(board)],
    ]);

    const entries = [];
    for (let i = 0; i < flat.length; i += 2) {
      entries.push({ rank: offset + i / 2 + 1, player: flat[i], score: parseScore(flat[i + 1]) });
    }
    return { board, total_players: total, limit, offset, entries };
  }

  async function getPlayer(board, player) {
    validateName(board, "invalid_board");
    validateName(player, "invalid_player");
    const [score, rank] = await pipeline([
      ["zscore", key(board), player],
      ["zrevrank", key(board), player],
    ]);
    if (score === null) throw new DomainError("not_found");
    return { player, score: parseScore(score), rank: rank + 1 };
  }

  // ------------------------------------------------------------ Write

  // Adds `points` (negative subtracts), creating the player if needed.
  async function addScore(board, player, points) {
    validateName(board, "invalid_board");
    validateName(player, "invalid_player");
    validateScore(points);
    const [newScore, rank] = await transaction([
      ["zincrby", key(board), points, player],
      ["zrevrank", key(board), player],
    ]);
    const entry = { player, score: parseScore(newScore), rank: rank + 1 };
    await broadcast(board, "score_updated", entry);
    return entry;
  }

  // Sets an absolute score. Returns { created, entry }.
  async function setScore(board, player, score) {
    validateName(board, "invalid_board");
    validateName(player, "invalid_player");
    validateScore(score);
    const [added, rank] = await transaction([
      ["zadd", key(board), score, player],
      ["zrevrank", key(board), player],
    ]);
    const entry = { player, score, rank: rank + 1 };
    await broadcast(board, "score_updated", entry);
    return { created: added === 1, entry };
  }

  async function removePlayer(board, player) {
    validateName(board, "invalid_board");
    validateName(player, "invalid_player");
    const [removed] = await pipeline([["zrem", key(board), player]]);
    if (removed !== 1) throw new DomainError("not_found");
    await broadcast(board, "player_removed", { player });
  }

  async function deleteBoard(board) {
    validateName(board, "invalid_board");
    const [deleted] = await pipeline([["del", key(board)]]);
    if (deleted !== 1) throw new DomainError("not_found");
    await broadcast(board, "board_cleared", {});
  }

  // ------------------------------------------------------------ Helpers

  async function broadcast(board, type, payload) {
    const message = JSON.stringify({ board, type, payload: { ...payload, board } });
    try {
      await redis.publish(EVENTS_CHANNEL, message);
    } catch (err) {
      // The write itself succeeded; a lost notification shouldn't fail it.
      console.error(`failed to publish ${type} for ${board}:`, err.message);
    }
  }

  const pipeline = (commands) => run(redis.pipeline(commands));
  // MULTI/EXEC so the write and the rank read see the same snapshot.
  const transaction = (commands) => run(redis.multi(commands));

  async function run(batch) {
    let results;
    try {
      results = await batch.exec();
    } catch (err) {
      throw new DomainError("redis", err.message);
    }
    if (!results) throw new DomainError("redis", "transaction aborted");
    const failed = results.find(([err]) => err);
    if (failed) throw new DomainError("redis", failed[0].message);
    return results.map(([, value]) => value);
  }

  return { top, getPlayer, addScore, setScore, removePlayer, deleteBoard };
}

function validateName(value, code) {
  if (typeof value !== "string" || !NAME_RE.test(value)) throw new DomainError(code);
}

// Redis stores scores as IEEE-754 doubles; integers are exact up to 2^53.
function validateScore(score) {
  if (!Number.isSafeInteger(score)) throw new DomainError("invalid_score");
}

// Redis returns scores as strings, e.g. "1500".
function parseScore(value) {
  return Number(value);
}
