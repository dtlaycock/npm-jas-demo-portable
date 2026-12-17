#!/usr/bin/env bash
# Source scan vs container scan: a GitHub token that only exists inside the image.
# Build the image first: ./demo-docker.sh (or docker build -t <image> .)
set -euo pipefail

# shellcheck source=scripts/lib.sh
. "$(cd "$(dirname "$0")" && pwd)/scripts/lib.sh"

cd "$DEMO_ROOT"

RUNTIME_DIR='lib/runtime'
COMPILED="$RUNTIME_DIR/stale-deploy.compiled"
ENV_FILE="$RUNTIME_DIR/embedded-auth.cfg"

require_cmd docker "Install Docker Desktop, Rancher Desktop or Colima."
docker info >/dev/null 2>&1 || die "The Docker daemon is not running."
resolve_server
resolve_image

section "Secrets: source (jf audit) vs container (jf docker scan)"
echo "Image: $IMAGE"

if ! docker image inspect "$IMAGE" >/dev/null 2>&1; then
  die "Image not found locally. Build it first:  ./demo-docker.sh   (or: docker build -t $IMAGE .)"
fi

# Make sure no image-only artifacts are lying around in the source tree.
rm -rf "$DEMO_ROOT/.cache" "$DEMO_ROOT/lib/stale" "$DEMO_ROOT/lib/runtime" "$DEMO_ROOT/deploy"

echo
echo "── 1. Source scan (what the IDE sees) ──"
echo "    Expect: secrets in src/config.js"
echo "    Expect NO: GitHub token under $RUNTIME_DIR/ (image-only)"
echo
jf audit --npm --secrets --vuln --server-id="$JF_SERVER_ID" --fail=false ${PROJECT_ARGS[@]+"${PROJECT_ARGS[@]}"}

echo
echo "── Preflight: image-only secrets under /app/$RUNTIME_DIR ──"
for f in "$COMPILED" "$ENV_FILE"; do
  docker run --rm "$IMAGE" test -f "/app/$f" \
    || die "MISSING: /app/$f in the image. Rebuild with: docker build --no-cache -t $IMAGE ."
done
docker run --rm "$IMAGE" sh -c "ls -la /app/$RUNTIME_DIR"

echo
echo "── 2. Container scan (what you ship) ──"
echo "    Expect: src/config.js secrets PLUS a GitHub token in /app/$RUNTIME_DIR/"
echo "    (look for it in embedded-auth.cfg and/or stale-deploy.compiled)"
echo
jf docker scan "$IMAGE" --secrets --vuln --server-id="$JF_SERVER_ID" --fail=false ${PROJECT_ARGS[@]+"${PROJECT_ARGS[@]}"}
