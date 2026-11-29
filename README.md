# Leaderboard — Phoenix + Redis example

A minimal Phoenix (API-only) application that stores real-time leaderboards
in Redis sorted sets and pushes every change to connected clients over
Phoenix Channels.

## Run it

```bash
docker compose up -d          # Redis 7 on localhost:6379
mix setup                     # fetch deps
mix phx.server                # http://localhost:4000
mix test                      # needs Redis running (uses DB 15)
```

Set `REDIS_URL` to point at another Redis (e.g. `redis://:password@host:6379/0`).

## Run it in Docker

```bash
mix phx.gen.release --docker               # generates Dockerfile + rel/overlays/bin/server
export SECRET_KEY_BASE=$(mix phx.gen.secret)
docker compose up --build                  # app on http://localhost:4000, Redis alongside
```

The compose file passes `PHX_SERVER=true` (so the endpoint starts listening),
points `REDIS_URL` at the `redis` service, and maps port 4000 to the host.

## Web UI (LiveView)

Open http://localhost:4000 for the `global` board, or
http://localhost:4000/leaderboards/<board> for any other. The page updates
live whenever scores change, whether through the page itself, the JSON API,
or the channel. You can add points and remove players from the page.

The browser JavaScript is the prebuilt bundles that ship inside the
`phoenix` and `phoenix_live_view` packages, served by `Plug.Static`, plus a
small `priv/static/assets/app.js`. There is no esbuild/Tailwind/npm step.

## HTTP API

| Method | Path | Body | Purpose |
|---|---|---|---|
| GET | `/api/leaderboards/:board?limit=10&offset=0` | – | Current state (top N, highest first) |
| POST | `/api/leaderboards/:board/scores` | `{"player","points"}` | Add points to a player (creates if new) |
| GET | `/api/leaderboards/:board/players/:player` | – | One player's score and rank |
| PUT | `/api/leaderboards/:board/players/:player` | `{"score"}` | Set an absolute score (201 if new, 200 if updated) |
| DELETE | `/api/leaderboards/:board/players/:player` | – | Remove a player |
| DELETE | `/api/leaderboards/:board` | – | Delete the whole board |

```bash
curl -X POST localhost:4000/api/leaderboards/global/scores \
     -H 'content-type: application/json' -d '{"player":"alice","points":120}'
# {"data":{"player":"alice","score":120,"rank":1}}

curl -X POST localhost:4000/api/leaderboards/global/scores \
     -H 'content-type: application/json' -d '{"player":"bob","points":90}'

curl 'localhost:4000/api/leaderboards/global?limit=5'
# {"data":{"board":"global","total_players":2,"limit":5,"offset":0,
#          "entries":[{"rank":1,"player":"alice","score":120},
#                     {"rank":2,"player":"bob","score":90}]}}

curl -X PUT localhost:4000/api/leaderboards/global/players/bob \
     -H 'content-type: application/json' -d '{"score":500}'

curl -X DELETE localhost:4000/api/leaderboards/global/players/alice
```

Errors come back as `{"errors": {"detail": "..."}}` with 400 (bad/missing
params), 404, 422 (invalid names or scores) or 503 (Redis unavailable).

## Real-time updates (Phoenix Channels)

Connect to `ws://localhost:4000/socket/websocket` and join
`leaderboard:<board>`. The join reply is the current top N, and every change
made through the HTTP API *or* the channel is pushed to all subscribers.

```js
import { Socket } from "phoenix"; // npm i phoenix

const socket = new Socket("ws://localhost:4000/socket");
socket.connect();

const channel = socket.channel("leaderboard:global", { limit: 10 });
channel.join().receive("ok", (board) => console.log("initial", board.entries));

channel.on("score_updated", (e) => console.log(`${e.player} → ${e.score} (#${e.rank})`));
channel.on("player_removed", (e) => console.log(`${e.player} removed`));
channel.on("board_cleared", () => console.log("board cleared"));

channel.push("add_score", { player: "carol", points: 15 })
       .receive("ok", (entry) => console.log("new score", entry));
channel.push("get_top", { limit: 3 }).receive("ok", (b) => console.log(b.entries));
```

## How it works

- **Storage** (`lib/leaderboard/board.ex`): each board is a sorted set at
  `lb:board:<name>`. `ZINCRBY` adds points, `ZADD` sets a score,
  `ZRANGE … REV WITHSCORES` reads the top, `ZREVRANK`/`ZSCORE` look up a
  player, `ZREM`/`DEL` delete. Writes run in `MULTI/EXEC` together with the
  rank lookup so the returned rank matches the write.
- **Broadcasts**: every mutation publishes `{:leaderboard_event, type, payload}`
  on `Leaderboard.PubSub`. The channel forwards these to clients; a LiveView
  or any other process can subscribe to `Leaderboard.Board.topic(board)` too.
  With multiple nodes clustered, Phoenix.PubSub carries broadcasts between them.
- **Scores** are integers within ±2^53 because Redis stores sorted-set
  scores as doubles. Ties are ordered by player name (Redis's rule).

## Going further

- **Connection pooling**: one Redix connection pipelines well, but under heavy
  load start several (`name: :"redix_#{i}"`) and pick one at random per call.
- **Auth**: `UserSocket.connect/3` and the API accept everyone; add a token
  check (e.g. `Phoenix.Token`) before exposing writes publicly.
- **Time-boxed boards**: use names like `weekly-2026-48` and `EXPIRE` the key.
- **Requires Redis ≥ 6.2** for `ZRANGE … REV`; on older versions swap in `ZREVRANGE`.
