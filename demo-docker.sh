#!/usr/bin/env bash
# Container JAS walkthrough: build the image, scan it, push it to your Docker repo.
# Requires a running Docker daemon. Run ./setup.sh first (so deps and server are set).
# Set DEMO_NO_PAUSE=1 to run without prompts, SKIP_PUSH=1 to build and scan only.
set -euo pipefail

# shellcheck source=scripts/lib.sh
. "$(cd "$(dirname "$0")" && pwd)/scripts/lib.sh"

cd "$DEMO_ROOT"

section "Container scan — environment check"
require_cmd docker "Install Docker Desktop, Rancher Desktop or Colima."
docker info >/dev/null 2>&1 || die "The Docker daemon is not running."
resolve_server
print_server
resolve_image
echo "Target image:     $IMAGE"
if [ -z "$DOCKER_IMAGE" ]; then
  check_repo "$DOCKER_REPO" docker
fi
pause

section "Build Docker image"
BUILD_ARGS=()
if [ -n "$DOCKER_NPM_REGISTRY" ]; then
  BUILD_ARGS+=(--build-arg "NPM_REGISTRY=$DOCKER_NPM_REGISTRY")
fi
if [ -n "$DOCKER_NPMRC_FILE" ]; then
  [ -f "$DOCKER_NPMRC_FILE" ] || die "DOCKER_NPMRC_FILE not found: $DOCKER_NPMRC_FILE"
  BUILD_ARGS+=(--secret "id=npmrc,src=$DOCKER_NPMRC_FILE")
fi
echo "Building: $IMAGE"
DOCKER_BUILDKIT=1 docker build ${BUILD_ARGS[@]+"${BUILD_ARGS[@]}"} -t "$IMAGE" "$DEMO_ROOT"
docker images "$IMAGE"
pause

section "Container scan — Secrets (shift-right vs IDE)"
echo "Compare with './demo-source.sh' secrets step: the GitHub token under lib/runtime/ exists only in the image."
jf docker scan "$IMAGE" --secrets --server-id="$JF_SERVER_ID" --fail=false ${PROJECT_ARGS[@]+"${PROJECT_ARGS[@]}"}
echo "Full source-vs-container contrast: ./demo-secrets-contrast.sh"
pause

section "Container scan — SCA + Contextual Analysis + Secrets"
echo "Container Contextual Analysis traces npm dependencies inside the image filesystem."
jf docker scan "$IMAGE" \
  --sca --secrets --vuln \
  --server-id="$JF_SERVER_ID" \
  --fail=false ${PROJECT_ARGS[@]+"${PROJECT_ARGS[@]}"}
pause

section "Container scan — SCA without Contextual Analysis"
jf docker scan "$IMAGE" \
  --sca --without-contextual-analysis --vuln \
  --server-id="$JF_SERVER_ID" \
  --fail=false ${PROJECT_ARGS[@]+"${PROJECT_ARGS[@]}"}

if [ "${SKIP_PUSH:-}" = "1" ]; then
  echo
  echo "SKIP_PUSH=1 — not pushing. Done."
  exit 0
fi
pause

section "Push to Artifactory Docker repo"
echo "Publishing so Xray can index the artifact for Platform UI drill-down."
REGISTRY_HOST="${IMAGE%%/*}"
if ! jf docker push "$IMAGE" \
  --build-name="$BUILD_NAME" \
  --build-number="$BUILD_NUMBER" \
  --server-id="$JF_SERVER_ID"; then
  die "Push failed. Make sure Docker is logged in to the registry: docker login $REGISTRY_HOST
(user: your Artifactory username; password: an access token or reference token)."
fi

section "Done"
echo "In the Platform UI ($JFROG_PLATFORM_URL):"
echo "  • Artifactory → Packages/Artifacts → ${DOCKER_REPO:-<docker repo>} → $IMAGE_NAME → open the Xray scan tab"
echo "  • Compare layer/package CVEs with applicability from Container Contextual Analysis"
echo "  • Contrast with the source scan from ./demo-source.sh"
