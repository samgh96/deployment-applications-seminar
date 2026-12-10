# Leaderboard — Elixir/Phoenix + React + Redis example

A small leaderboard app. It stores real-time leaderboards in Redis sorted sets
and pushes every change to connected clients over Phoenix Channels.

- **Backend** (`lib/`): Elixir with Phoenix (JSON API and Channels), Bandit,
  and Redix. `Phoenix.PubSub` runs over Redis (`phoenix_pubsub_redis`), so
  every replica sees every update without Erlang clustering.
- **Web UI** (`web/`): React, built with Vite into `priv/static` and served
  by Phoenix. It talks to the channel with the official `phoenix` npm client.
- **Redis**: Azure Managed Redis in production (`deploy/terraform`), and a
  local Redis 7.4 container in development.

## Run it

```bash
docker compose up -d redis    # Redis 7.4 on localhost:6379
mix setup                     # mix deps.get + npm install
mix phx.server                # API + channels on :4000
npm run dev                   # in a second terminal: UI with hot reload on http://localhost:5173
mix test                      # needs Redis running (uses DB 15)
```

For a production-style run, `npm run build` writes the UI to `priv/static`,
and then `mix phx.server` serves everything on http://localhost:4000.

Environment variables (read at runtime by `config/runtime.exs`):

| Variable | Default | Purpose |
|---|---|---|
| `PORT` | `4000` | HTTP port (prod; dev uses 4000, test 4002) |
| `REDIS_URL` | `redis://localhost:6379/0` | `redis://` or, for TLS, `rediss://host:10000` |
| `REDIS_PASSWORD` | – | Overrides the password in `REDIS_URL` (the Azure access key) |
| `ALLOWED_ORIGINS` | any | Comma-separated origins allowed to open the socket |
| `PHX_SERVER` | – | Starts the HTTP listener in a release (`bin/server` sets it) |

## Run it in Docker

```bash
docker compose up --build     # app on http://localhost:4000, Redis alongside
```

The Dockerfile builds the React app with Node, compiles the Elixir release
with it in `priv/static`, and ships only the release on slim Debian.

## Web UI

Open http://localhost:4000 for the `global` board, or
http://localhost:4000/leaderboards/<board> for any other. The page updates
live whenever scores change, whether the change comes from the page, the JSON
API, or the channel. You can add points and remove players from the page.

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

## Real-time updates (Phoenix Channels)

Connect a Phoenix socket to `/socket` and join `leaderboard:<board>`. The
join reply is the current top N. After that, every change is pushed to all
subscribers, whether it came through the HTTP API or the channel, and
whichever replica handled it.

```js
import { Socket } from "phoenix";

const socket = new Socket("/socket");   // or "ws://localhost:4000/socket" outside the browser
socket.connect();

const channel = socket.channel("leaderboard:global", { limit: 10 });
channel.on("score_updated", (p) => console.log("score_updated", p));   // {board, player, score, rank}
channel.on("player_removed", (p) => console.log("player_removed", p)); // {board, player}
channel.on("board_cleared", (p) => console.log("board_cleared", p));   // {board}

channel.join().receive("ok", (top) => console.log("top 10", top));

channel.push("add_score", { player: "carol", points: 15 })
  .receive("ok", (entry) => console.log(entry))
  .receive("error", ({ reason }) => console.error(reason));

channel.push("get_top", { limit: 3, offset: 0 }).receive("ok", (page) => console.log(page));
```

`web/src/socket.js` wraps this for the React app. The Phoenix client
reconnects, re-joins and sends a heartbeat every 30 s, which also keeps
idle connections from being cut by the Azure load balancer.

## How it works

- **Storage** (`lib/leaderboard/board.ex`): each board is a sorted set at
  `lb:board:<name>`. `ZINCRBY` adds points, `ZADD` sets a score,
  `ZREVRANGE … WITHSCORES` reads the top, `ZREVRANK`/`ZSCORE` look up a
  player, `ZREM`/`DEL` delete. Writes run in `MULTI/EXEC` together with the
  rank lookup so the returned rank matches the write.
- **Broadcasts**: every mutation is broadcast on `Leaderboard.PubSub` under
  the board's topic, and `LeaderboardWeb.LeaderboardChannel` pushes it to its
  client. PubSub uses the Redis adapter, so the broadcast is `PUBLISH`ed to
  Redis and every replica delivers it to its own channels. The replicas
  don't need to know about each other, so there is no Erlang distribution
  (`RELEASE_DISTRIBUTION=none`), no EPMD and no cookie.
- **Scores** are integers within ±2^53 because Redis stores sorted-set
  scores as doubles. Ties are ordered by player name (Redis's rule).
- **Any Redis version**: reads use `ZREVRANGE` rather than `ZRANGE … REV`
  (6.2+), and each `MULTI/EXEC` touches a single key, so it also works with
  Azure Managed Redis's clustered endpoint.

## Deploy to Azure

`deploy/terraform` creates the cheapest setup that runs the app, sized for an
Azure for Students subscription:

- **AKS** on the Free tier with one `Standard_B2als_v2` node (2 vCPUs, 4 GB,
  the cheapest size AKS accepts), a 30 GB OS disk and no autoscaler. Both app
  replicas share the node. No Container Insights / Log Analytics, since logs
  are billed per GB (`kubectl logs` still works).
- **ACR** Basic.
- **Azure Managed Redis** `Balanced_B0` without high availability (the
  smallest size: single node, no SLA, no persistence), TLS only on port
  10000, eviction off so leaderboards are never evicted. Azure Cache for
  Redis is retiring and no longer accepts new caches.
- **No private endpoint** (it costs extra). Redis uses its public endpoint,
  and Managed Redis has no IP firewall, so the access key (stored only in
  Terraform state and the `leaderboard-secrets` Secret) is its only
  protection. Treat it like a password.
- **Region** `spaincentral`: Azure for Students only allows a few regions
  (`az policy assignment list` shows them), and `westeurope` isn't one.

Everything is a variable. For a sturdier setup, raise `node_vm_size`,
`node_count`, `redis_sku_name` (e.g. `Balanced_B1`) and
`redis_high_availability`.

```bash
cd deploy/terraform
cp terraform.tfvars.example terraform.tfvars   # set subscription_id etc.
terraform init && terraform apply
cd ../..
./scripts/deploy_azure.sh
```

`scripts/deploy_azure.sh` builds the image locally with docker or podman and
pushes it to ACR (`BUILD=acr` builds it in Azure with ACR Tasks instead,
which Azure for Students subscriptions don't allow). It stores the Redis access
key in the `leaderboard-secrets` Secret (`REDIS_PASSWORD`). It then writes a
kustomize overlay that sets `REDIS_URL` (`rediss://<cache>:10000`) and
`ALLOWED_ORIGINS`, and applies it.

The cluster credentials are written to `deploy/kubeconfig` (git-ignored, or
the path in `KUBECONFIG_FILE`) and are not merged into `~/.kube/config`. To
use `kubectl` afterwards:

```bash
export KUBECONFIG=$PWD/deploy/kubeconfig
kubectl -n leaderboard get pods
```

Upgrading a cluster that ran the earlier version with in-cluster Redis and
Erlang clustering? `kubectl apply` does not remove those resources, so delete
them yourself. Existing scores in that Redis are not migrated.

```bash
kubectl -n leaderboard delete statefulset/redis service/redis service/leaderboard-headless \
  networkpolicy/allow-redis-from-web networkpolicy/allow-web-cluster
```

Notes:

- **Durability**: without high availability the cache has no replica and
  no persistence, so maintenance on it can lose the scores.
  `redis_high_availability = true` adds a replica.
- **Cost**: the node, the Redis cache, the load balancer (billed per rule)
  and its public IPs account for most of the bill. `az aks stop -g <rg> -n
  <cluster>` stops paying for the node between sessions, and
  `terraform destroy` removes everything.

## Going further

- **Auth**: the API and socket accept everyone. Add a token check before
  exposing writes publicly.
- **Entra ID for Redis**: swap the access key for workload identity
  (`access_keys_authentication_enabled = false`) once AKS workload identity is
  wired up.
- **Time-boxed boards**: use names like `weekly-2026-48` and `EXPIRE` the key.
