# Leaderboard — Node.js + React + Redis example

A small leaderboard app. It stores real-time leaderboards in Redis sorted sets
and pushes every change to connected clients over WebSockets.

- **Server** (`server/`): Node.js with Express (HTTP API), `ws` (WebSocket),
  and `ioredis`.
- **Web UI** (`web/`): React, built with Vite and served by the Node server.
- **Redis**: Azure Cache for Redis in production (`deploy/terraform`), and a
  local Redis 6.0 container in development.

## Run it

```bash
docker compose up -d redis    # Redis 6.0 on localhost:6379
npm install
npm run dev                   # API + WebSocket on :4000, UI with hot reload on http://localhost:5173
npm test                      # needs Redis running (uses DB 15)
```

For a production-style run, `npm run build && npm start` serves everything
on http://localhost:4000.

Environment variables:

| Variable | Default | Purpose |
|---|---|---|
| `PORT` | `4000` | HTTP port |
| `REDIS_URL` | `redis://localhost:6379` | `redis://` or, for TLS, `rediss://host:6380/0` |
| `REDIS_PASSWORD` | – | Overrides the password in `REDIS_URL` (the Azure access key) |
| `ALLOWED_ORIGINS` | any | Comma-separated origins allowed to open the WebSocket |
| `STATIC_DIR` | `./dist` | Built React app |

## Run it in Docker

```bash
docker compose up --build     # app on http://localhost:4000, Redis alongside
```

## Web UI

Open http://localhost:4000 for the `global` board, or
http://localhost:4000/leaderboards/<board> for any other. The page updates
live whenever scores change, whether the change comes from the page, the JSON
API, or the socket. You can add points and remove players from the page.

## HTTP API

| Method | Path | Body | Purpose |
|---|---|---|---|
| GET | `/api/leaderboards/:board?limit=10&offset=0` | – | Current state (top N, highest first) |
| POST | `/api/leaderboards/:board/scores` | `{"player","points"}` | Add points to a player (creates if new) |
| GET | `/api/leaderboards/:board/players/:player` | – | One player's score and rank |
| PUT | `/api/leaderboards/:board/players/:player` | `{"score"}` | Set an absolute score (201 if new, 200 if updated) |
| DELETE | `/api/leaderboards/:board/players/:player` | – | Remove a player |
| DELETE | `/api/leaderboards/:board` | – | Delete the whole board |
| GET | `/healthz`, `/readyz` | – | Liveness; readiness (pings Redis) |

```bash
curl -X POST localhost:4000/api/leaderboards/global/scores \
     -H 'content-type: application/json' -d '{"player":"alice","points":120}'
# {"data":{"player":"alice","score":120,"rank":1}}

curl 'localhost:4000/api/leaderboards/global?limit=5'
# {"data":{"board":"global","total_players":1,"limit":5,"offset":0,
#          "entries":[{"rank":1,"player":"alice","score":120}]}}

curl -X PUT localhost:4000/api/leaderboards/global/players/bob \
     -H 'content-type: application/json' -d '{"score":500}'

curl -X DELETE localhost:4000/api/leaderboards/global/players/alice
```

Errors come back as `{"errors": {"detail": "..."}}` with 400 (bad/missing
params), 404, 422 (invalid names or scores) or 503 (Redis unavailable).
`scripts/api_test.sh` runs a curl test suite against a running server.

## Real-time updates (WebSocket)

Connect to `ws://localhost:4000/socket` and exchange JSON frames. Join
`leaderboard:<board>`. The join reply is the current top N. After that, every
change is pushed to all subscribers, whether it came through the HTTP API or
the socket, and whichever replica handled it.

```js
const ws = new WebSocket("ws://localhost:4000/socket");
let ref = 0;
const send = (event, payload = {}) =>
  ws.send(JSON.stringify({ ref: ++ref, topic: "leaderboard:global", event, payload }));

ws.onopen = () => {
  send("join", { limit: 10 });                     // reply: current top 10
  send("add_score", { player: "carol", points: 15 }); // reply: carol's new entry
  send("get_top", { limit: 3 });                   // reply: a page of the board
};

ws.onmessage = ({ data }) => {
  const msg = JSON.parse(data);
  if (msg.event === "reply") console.log(msg.ref, msg.status, msg.response); // status: ok | error
  else console.log(msg.event, msg.payload); // score_updated | player_removed | board_cleared
};
```

`web/src/socket.js` is a small client with reconnect/re-join that the React app uses.

## How it works

- **Storage** (`server/board.js`): each board is a sorted set at
  `lb:board:<name>`. `ZINCRBY` adds points, `ZADD` sets a score,
  `ZREVRANGE … WITHSCORES` reads the top, `ZREVRANK`/`ZSCORE` look up a
  player, `ZREM`/`DEL` delete. Writes run in `MULTI/EXEC` together with the
  rank lookup so the returned rank matches the write.
- **Broadcasts**: every mutation is `PUBLISH`ed on the Redis channel
  `lb:events`. Each server instance subscribes to it
  (`server/realtime.js`) and forwards events to its WebSocket clients that
  joined that board. Redis therefore fans updates out across all replicas, and
  the replicas don't need to know about each other.
- **Scores** are integers within ±2^53 because Redis stores sorted-set
  scores as doubles. Ties are ordered by player name (Redis's rule).
- **Redis 6.0 compatible**: Azure Cache for Redis runs Redis 6.0, so the app
  avoids 6.2+ commands such as `ZRANGE … REV`.

## Deploy to Azure

`deploy/terraform` creates a resource group, VNet, ACR, AKS, and an
**Azure Cache for Redis** instance:

- Standard C1 by default (`redis_sku_name`, `redis_capacity`).
- TLS only (port 6380, TLS ≥ 1.2).
- `maxmemory-policy noeviction`, so leaderboards are never evicted.
- Reachable only through a private endpoint in the VNet. Public network access
  is disabled, and a `privatelink.redis.cache.windows.net` DNS zone makes the
  cache hostname resolve to the private IP inside AKS.

```bash
cd deploy/terraform
cp terraform.tfvars.example terraform.tfvars   # set subscription_id etc.
terraform init && terraform apply
cd ../..
./scripts/deploy_azure.sh
```

`scripts/deploy_azure.sh` builds the image in ACR and stores the Redis access
key in the `leaderboard-secrets` Secret (`REDIS_PASSWORD`). It then writes a
kustomize overlay that sets `REDIS_URL` (`rediss://<cache>:6380/0`) and
`ALLOWED_ORIGINS`, and applies it.

Upgrading a cluster that ran the earlier Phoenix version? `kubectl apply` does
not remove the old in-cluster Redis and the Erlang clustering resources, so
delete them yourself. Existing scores in that Redis are not migrated.

```bash
kubectl -n leaderboard delete statefulset/redis service/redis service/leaderboard-headless \
  networkpolicy/allow-redis-from-web networkpolicy/allow-web-cluster
```

Notes:

- **Durability**: Basic/Standard caches have no persistence. A Standard cache
  survives a node failure thanks to its replica, but a full outage loses
  data. Use Premium with RDB/AOF persistence if the scores matter.
- **Retirement**: Microsoft has announced the retirement of Azure Cache for
  Redis in favour of Azure Managed Redis (`azurerm_managed_redis`). The app
  works unchanged with either, since both expose a TLS Redis endpoint.

## Going further

- **Auth**: the API and socket accept everyone. Add a token check before
  exposing writes publicly.
- **Entra ID for Redis**: swap the access key for workload identity
  (`access_keys_authentication_enabled = false`) once AKS workload identity is
  wired up.
- **Time-boxed boards**: use names like `weekly-2026-48` and `EXPIRE` the key.
