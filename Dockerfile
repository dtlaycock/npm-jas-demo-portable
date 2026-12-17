# Synthetic demo image — intentionally vulnerable dependencies and config.
# Self-contained: dependencies are installed inside the build from the committed
# package-lock.json, so no pre-installed node_modules is needed.
#
# Optional build inputs (./demo-docker.sh wires these up from demo.env):
#   --build-arg NPM_REGISTRY=<url>       npm registry for `npm ci` (default: public registry)
#   --secret id=npmrc,src=<file>         .npmrc with auth, mounted only during `npm ci`
#   --secret id=cacert,src=<file>        extra CA bundle (PEM) for networks that inspect TLS
#   --build-arg DEPS_SOURCE=host         skip `npm ci` in the build and copy the node_modules
#                                        you installed on the host with ./setup.sh
# Secrets are mounted for one RUN step only and never stored in a layer.

ARG NODE_IMAGE=node:20-alpine
ARG DEPS_SOURCE=build

# ── Stage 1a: install production dependencies inside the build ───────────────
FROM ${NODE_IMAGE} AS deps-build
WORKDIR /build
ARG NPM_REGISTRY=https://registry.npmjs.org/
COPY package.json package-lock.json ./
# npm can crash on TLS errors yet exit 0 and leave empty package folders, so the
# result is verified with `npm ls` rather than trusting npm's exit code.
RUN --mount=type=secret,id=npmrc,target=/root/.npmrc,required=false \
    --mount=type=secret,id=cacert,target=/run/secrets/cacert,required=false \
    if [ -s /run/secrets/cacert ]; then export NODE_EXTRA_CA_CERTS=/run/secrets/cacert; fi; \
    npm ci --omit=dev --no-audit --no-fund --registry="${NPM_REGISTRY}"; \
    npm ls --omit=dev --all >/dev/null 2>&1 || { \
      echo "ERROR: npm could not install the dependencies inside the build." >&2; \
      echo "  - Network inspects TLS (UNABLE_TO_GET_ISSUER_CERT_LOCALLY)? Set DOCKER_CA_CERT_FILE in demo.env." >&2; \
      echo "  - Cannot reach registry.npmjs.org? Set DOCKER_NPM_REGISTRY (and DOCKER_NPMRC_FILE) in demo.env." >&2; \
      echo "  - Or install on the host (./setup.sh) and set DOCKER_DEPS_FROM_HOST=1 in demo.env." >&2; \
      exit 1; }

# ── Stage 1b: use the node_modules installed on the host ─────────────────────
FROM scratch AS deps-host
COPY node_modules /build/node_modules

# Selected by --build-arg DEPS_SOURCE (build | host); unused stages are skipped.
FROM deps-${DEPS_SOURCE} AS deps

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
