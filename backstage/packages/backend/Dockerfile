# Multi-stage Dockerfile for the Backstage backend.
#
# Unlike the host-build alternative, the ENTIRE build (yarn install + tsc + bundle)
# runs inside docker, so `docker build` is self-contained: no host Node/yarn toolchain
# and no pre-run `yarn build:backend` are required. Build with the repo root as the
# context:  docker image build . -f packages/backend/Dockerfile --tag <ecr>:latest
#
# Requires BuildKit (default in modern Docker; else set DOCKER_BUILDKIT=1) for the
# cache mounts and for the node-owned WORKDIR to be created correctly.
# See https://backstage.io/docs/deployment/docker#multi-stage-build

# Stage 1 - yarn install skeleton: keep only each package's package.json so the
# dependency-install layer is cached until a manifest (not source) changes.
FROM node:24-trixie-slim AS packages

WORKDIR /app
COPY .yarn ./.yarn
COPY .yarnrc.yml package.json yarn.lock backstage.json ./

COPY packages packages
# Local plugins live in plugins/ in this repo; include their manifests too.
COPY plugins plugins

RUN find packages plugins \! -name "package.json" -mindepth 2 -maxdepth 2 -exec rm -rf {} \+

# Stage 2 - install all deps and build the backend bundle.
FROM node:24-trixie-slim AS build

# Native-module toolchain: python3/g++ for node-gyp (isolate-vm, used by the
# scaffolder) and the sqlite3 headers for better-sqlite3.
ENV PYTHON=/usr/bin/python3
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt,sharing=locked \
    apt-get update && \
    apt-get install -y --no-install-recommends python3 g++ build-essential libsqlite3-dev && \
    rm -rf /var/lib/apt/lists/*

USER node
WORKDIR /app

# Install against the manifest skeleton first (cached across source-only edits).
COPY --from=packages --chown=node:node /app .
RUN --mount=type=cache,target=/home/node/.cache/yarn,sharing=locked,uid=1000,gid=1000 \
    yarn install --immutable

# Then the full source, and compile + bundle the backend.
COPY --chown=node:node . .
RUN yarn tsc
RUN yarn build:backend

# Stage 3 - runtime image: production deps only, no build toolchain or source.
FROM node:24-trixie-slim

# isolate-vm (scaffolder) + better-sqlite3 native runtime deps.
ENV PYTHON=/usr/bin/python3
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt,sharing=locked \
    apt-get update && \
    apt-get install -y --no-install-recommends python3 g++ build-essential libsqlite3-dev && \
    rm -rf /var/lib/apt/lists/*

# From here on we run as the least-privileged `node` user.
USER node
WORKDIR /app

ENV NODE_ENV=production
# Disables the Node snapshot so the scaffolder's isolate-vm works.
ENV NODE_OPTIONS="--no-node-snapshot"

# Yarn config + install skeleton from the build stage, then production-only install.
COPY --from=build --chown=node:node /app/.yarn ./.yarn
COPY --from=build --chown=node:node /app/.yarnrc.yml /app/backstage.json ./
COPY --from=build --chown=node:node /app/yarn.lock /app/package.json /app/packages/backend/dist/skeleton.tar.gz ./
RUN tar xzf skeleton.tar.gz && rm skeleton.tar.gz

RUN --mount=type=cache,target=/home/node/.cache/yarn,sharing=locked,uid=1000,gid=1000 \
    yarn workspaces focus --all --production && rm -rf "$(yarn cache clean)"

# The built backend bundle.
COPY --from=build --chown=node:node /app/packages/backend/dist/bundle.tar.gz ./
RUN tar xzf bundle.tar.gz && rm bundle.tar.gz

# Runtime config (from the context, so a config-only change does not rebuild the app).
COPY --chown=node:node app-config*.yaml ./
# Remove the next line if you do not need the example catalog entities.
COPY --from=build --chown=node:node /app/examples ./examples

CMD ["node", "packages/backend", "--config", "app-config.yaml", "--config", "app-config.production.yaml"]
