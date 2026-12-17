# Synthetic demo image — intentionally vulnerable dependencies and config.
# Fully self-contained: dependencies are installed inside the build from the
# committed package-lock.json, so no pre-installed node_modules is needed.
#
# Optional build inputs:
#   --build-arg NPM_REGISTRY=<url>          npm registry for `npm ci`
#                                           (default: public registry)
#   --secret id=npmrc,src=<file>            .npmrc with auth, mounted only during
#                                           `npm ci` (never stored in a layer)
# ./demo-docker.sh wires these up from DOCKER_NPM_REGISTRY / DOCKER_NPMRC_FILE in demo.env.

ARG NODE_IMAGE=node:20-alpine

# ── Stage 1: install production dependencies ─────────────────────────────────
FROM ${NODE_IMAGE} AS deps
WORKDIR /build
ARG NPM_REGISTRY=https://registry.npmjs.org/
COPY package.json package-lock.json ./
RUN --mount=type=secret,id=npmrc,target=/root/.npmrc,required=false \
    npm ci --omit=dev --no-audit --no-fund --registry="${NPM_REGISTRY}"

# ── Stage 2: create image-only secrets as files ──────────────────────────────
# `jf docker scan` indexes COPY layers reliably; RUN-only layers are often missed.
FROM ${NODE_IMAGE} AS image-only-secrets
WORKDIR /build
ENV BUILD_ARTIFACTS_DIR=/build
COPY scripts/write-stale-build-cache.js ./scripts/
RUN node scripts/write-stale-build-cache.js

# ── Final image ──────────────────────────────────────────────────────────────
FROM ${NODE_IMAGE}
WORKDIR /app

COPY package.json package-lock.json ./
COPY --from=deps /build/node_modules ./node_modules
COPY src ./src
COPY infra ./infra

# Shift-right secrets demo: GitHub token exists only in the shipped image, not in the source tree.
COPY --from=image-only-secrets /build/lib/runtime ./lib/runtime
COPY --from=image-only-secrets /build/deploy ./deploy

RUN addgroup -S app && adduser -S app -G app \
  && chown -R app:app /app
USER app

EXPOSE 3000
CMD ["node", "src/index.js"]
