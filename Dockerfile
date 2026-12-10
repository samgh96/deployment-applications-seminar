# Three stages: build the React app with Node, build the Elixir release with
# the frontend in priv/static, then ship only the release on slim Debian.
#
#   - https://hub.docker.com/r/hexpm/elixir/tags - for the builder image
#   - https://hub.docker.com/_/debian/tags       - for the runner image
#
# Use the same Debian version for the builder and runner images.

ARG ELIXIR_VERSION=1.18.4
ARG OTP_VERSION=28.5.0.2
ARG DEBIAN_VERSION=trixie-20260610-slim
ARG NODE_VERSION=22

ARG BUILDER_IMAGE="docker.io/hexpm/elixir:${ELIXIR_VERSION}-erlang-${OTP_VERSION}-debian-${DEBIAN_VERSION}"
ARG RUNNER_IMAGE="docker.io/debian:${DEBIAN_VERSION}"

# ---------------------------------------------------------------- Frontend
FROM docker.io/library/node:${NODE_VERSION}-bookworm-slim AS assets
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY vite.config.js ./
COPY web web
# Writes /app/priv/static (index.html + hashed bundles under assets/).
RUN npm run build

# ---------------------------------------------------------------- Release
FROM ${BUILDER_IMAGE} AS builder

RUN apt-get update \
  && apt-get install -y --no-install-recommends build-essential git \
  && rm -rf /var/lib/apt/lists/*

WORKDIR /app
RUN mix local.hex --force \
  && mix local.rebar --force

ENV MIX_ENV="prod"

COPY mix.exs mix.lock ./
RUN mix deps.get --only $MIX_ENV
RUN mkdir config

# Compile-time config first so config changes recompile the dependencies.
COPY config/config.exs config/${MIX_ENV}.exs config/
RUN mix deps.compile

COPY --from=assets /app/priv/static priv/static
COPY lib lib
RUN mix compile

# Changes to config/runtime.exs don't require recompiling the code.
COPY config/runtime.exs config/
COPY rel rel
RUN mix release

# ---------------------------------------------------------------- Runtime
FROM ${RUNNER_IMAGE} AS final

# ca-certificates: Redix verifies the Azure Cache for Redis TLS certificate
# against the system CA store.
RUN apt-get update \
  && apt-get install -y --no-install-recommends libstdc++6 openssl libncurses6 locales ca-certificates \
  && rm -rf /var/lib/apt/lists/*

RUN sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen \
  && locale-gen

ENV LANG=en_US.UTF-8 LANGUAGE=en_US:en LC_ALL=en_US.UTF-8
ENV MIX_ENV=prod PORT=4000

# Replicas share state through Redis, not Erlang distribution, so no EPMD,
# node names or cookies are needed.
ENV RELEASE_DISTRIBUTION=none

# The root filesystem is read-only in Kubernetes; /tmp is an emptyDir.
ENV RELEASE_TMP=/tmp ERL_CRASH_DUMP=/tmp/erl_crash.dump

# uid/gid 1000: the Kubernetes pod security context runs as this user.
RUN groupadd --gid 1000 app \
  && useradd --uid 1000 --gid app --no-create-home --shell /usr/sbin/nologin app

WORKDIR /app
COPY --from=builder --chown=app:app /app/_build/prod/rel/leaderboard ./

USER app
EXPOSE 4000

# bin/server sets PHX_SERVER=true and starts the release, which handles
# SIGTERM (graceful shutdown) itself.
CMD ["/app/bin/server"]
