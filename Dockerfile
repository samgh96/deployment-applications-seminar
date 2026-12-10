# Build the React app, then ship it with the Node.js server in a slim image.

ARG NODE_VERSION=22
ARG DEBIAN_VERSION=bookworm

FROM docker.io/library/node:${NODE_VERSION}-${DEBIAN_VERSION}-slim AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY vite.config.js ./
COPY web web
RUN npm run build

FROM docker.io/library/node:${NODE_VERSION}-${DEBIAN_VERSION}-slim AS deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev

FROM docker.io/library/node:${NODE_VERSION}-${DEBIAN_VERSION}-slim AS final
ENV NODE_ENV=production PORT=4000
WORKDIR /app
COPY --from=deps /app/node_modules node_modules
COPY --from=build /app/dist dist
COPY package.json ./
COPY server server

# Built into the base image: uid/gid 1000 (k8s runs the pod as this user).
USER node
EXPOSE 4000

# Node handles SIGTERM itself (see server/index.js), so it can run as PID 1.
CMD ["node", "server/index.js"]
