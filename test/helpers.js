// Tests need a Redis on localhost:6379 (`docker compose up -d redis`) and use
// logical database 15 so they never touch dev data.
import { start } from "../server/index.js";

export const TEST_REDIS_URL = process.env.TEST_REDIS_URL ?? "redis://localhost:6379/15";

let n = 0;
export const uniqueBoard = (prefix) => `${prefix}_${process.pid}_${Date.now()}_${++n}`;

export async function startServer() {
  const app = await start({ port: 0, redisUrl: TEST_REDIS_URL, staticDir: null });
  // Commands fail fast while disconnected, so wait for the connection.
  await new Promise((resolve) => (app.redis.status === "ready" ? resolve() : app.redis.once("ready", resolve)));
  app.url = `http://localhost:${app.port}`;
  return app;
}
