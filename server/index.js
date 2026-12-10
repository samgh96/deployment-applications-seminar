// Entry point: wires Redis, the HTTP API and the WebSocket server together.
//
// Environment:
//   PORT             HTTP port (default 4000)
//   REDIS_URL        redis://host:6379/0, or rediss://host:6380/0 for TLS
//                    (Azure Cache for Redis only accepts TLS, on port 6380)
//   REDIS_PASSWORD   Overrides any password in REDIS_URL (Azure access key)
//   ALLOWED_ORIGINS  Comma-separated origins allowed to open the WebSocket,
//                    e.g. http://leaderboard.example.com (default: any)
//   STATIC_DIR       Built React app to serve (default: ./dist)

import http from "node:http";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { Redis } from "ioredis";
import { createApp } from "./app.js";
import { createBoard } from "./board.js";
import { attachRealtime } from "./realtime.js";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");

function redisClient(url, password, overrides = {}) {
  const client = new Redis(url, {
    ...(password ? { password } : {}),
    // Fail fast with 503 instead of queueing requests while disconnected.
    enableOfflineQueue: false,
    maxRetriesPerRequest: 1,
    commandTimeout: 5_000,
    // Azure Cache for Redis closes connections idle for 10 minutes.
    keepAlive: 30_000,
    retryStrategy: (times) => Math.min(times * 200, 5_000),
    ...overrides,
  });
  client.on("error", (err) => console.error(`Redis: ${err.message}`));
  return client;
}

export async function start({
  port = Number(process.env.PORT ?? 4000),
  redisUrl = process.env.REDIS_URL ?? "redis://localhost:6379",
  redisPassword = process.env.REDIS_PASSWORD,
  allowedOrigins = (process.env.ALLOWED_ORIGINS ?? "").split(",").map((s) => s.trim()).filter(Boolean),
  staticDir = process.env.STATIC_DIR ?? path.join(ROOT, "dist"),
} = {}) {
  const redis = redisClient(redisUrl, redisPassword);
  // Pub/Sub needs a dedicated connection; it queues SUBSCRIBE until ready
  // and ioredis re-subscribes automatically after a reconnect.
  const subscriber = redisClient(redisUrl, redisPassword, {
    enableOfflineQueue: true,
    maxRetriesPerRequest: null,
    commandTimeout: undefined,
  });

  const board = createBoard(redis);
  const server = http.createServer(createApp({ board, redis, staticDir }));
  const wss = await attachRealtime({ server, board, subscriber, allowedOrigins });

  await new Promise((resolve) => server.listen(port, resolve));

  async function stop() {
    for (const ws of wss.clients) ws.close(1001, "server shutting down");
    await new Promise((resolve) => wss.close(resolve));
    server.closeAllConnections();
    await new Promise((resolve) => server.close(resolve));
    redis.disconnect();
    subscriber.disconnect();
  }

  return { server, port: server.address().port, board, redis, stop };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const app = await start();
  console.log(`Leaderboard listening on http://localhost:${app.port}`);

  for (const signal of ["SIGTERM", "SIGINT"]) {
    process.once(signal, async () => {
      console.log(`${signal} received, shutting down`);
      await app.stop();
      process.exit(0);
    });
  }
}
