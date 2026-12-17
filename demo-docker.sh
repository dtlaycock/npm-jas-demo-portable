#!/usr/bin/env bash
# Container JAS scans: build the image, scan it, push it to your Docker repo.
# Requires a running Docker daemon. Run ./setup.sh first (so the server is set).
#
#   ./demo-docker.sh                  pick a step from a menu (repeat until you quit)
#   ./demo-docker.sh build secrets    run just those steps
#   ./demo-docker.sh all              run every step in order, pausing between them
#   DEMO_NO_PAUSE=1 ./demo-docker.sh  run every step with no prompts
#   SKIP_PUSH=1 ./demo-docker.sh all  everything except the push
#
# Scan steps build the image first if it isn't present locally.
set -euo pipefail

# shellcheck source=scripts/lib.sh
. "$(cd "$(dirname "$0")" && pwd)/scripts/lib.sh"

cd "$DEMO_ROOT"

image_present() {
  docker image inspect "$IMAGE" >/dev/null 2>&1
}

build_image() {
  section "Build Docker image"
  local build_args=()
  if [ -n "$DOCKER_NPM_REGISTRY" ]; then
    build_args+=(--build-arg "NPM_REGISTRY=$DOCKER_NPM_REGISTRY")
  fi
  if [ -n "$DOCKER_NPMRC_FILE" ]; then
    [ -f "$DOCKER_NPMRC_FILE" ] || die "DOCKER_NPMRC_FILE not found: $DOCKER_NPMRC_FILE"
    build_args+=(--secret "id=npmrc,src=$DOCKER_NPMRC_FILE")
  fi
  if [ -n "$DOCKER_CA_CERT_FILE" ]; then
    [ -f "$DOCKER_CA_CERT_FILE" ] || die "DOCKER_CA_CERT_FILE not found: $DOCKER_CA_CERT_FILE"
    build_args+=(--secret "id=cacert,src=$DOCKER_CA_CERT_FILE")
  fi
  if [ "$DOCKER_DEPS_FROM_HOST" = "1" ]; then
    [ -d "$DEMO_ROOT/node_modules" ] || die "DOCKER_DEPS_FROM_HOST=1 but node_modules is missing. Run ./setup.sh first."
    build_args+=(--build-arg "DEPS_SOURCE=host")
    echo "Using the node_modules installed on this machine (DOCKER_DEPS_FROM_HOST=1)."
  fi
  echo "Building: $IMAGE"
  DOCKER_BUILDKIT=1 docker build ${build_args[@]+"${build_args[@]}"} -t "$IMAGE" "$DEMO_ROOT"
  docker images "$IMAGE"
}

ensure_image() {
  if ! image_present; then
    echo "Image $IMAGE is not built yet — building it first."
    build_image
  fi
}

# --vuln prints the findings themselves; see the note in demo-source.sh.
scan() {
  ensure_image
  jf docker scan "$IMAGE" "$@" --vuln --server-id="$JF_SERVER_ID" --fail=false ${PROJECT_ARGS[@]+"${PROJECT_ARGS[@]}"}
}

push_image() {
  section "Push to Artifactory Docker repo"
  if [ "${SKIP_PUSH:-}" = "1" ]; then
    echo "SKIP_PUSH=1 — not pushing."
    return 0
  fi
  ensure_image
  echo "Publishing so Xray can index the artifact for Platform UI drill-down."
  local registry_host="${IMAGE%%/*}"
  if ! jf docker push "$IMAGE" \
    --build-name="$BUILD_NAME" \
    --build-number="$BUILD_NUMBER" \
    --server-id="$JF_SERVER_ID"; then
    die "Push failed. Make sure Docker is logged in to the registry: docker login $registry_host
(user: your Artifactory username; password: an access token or reference token)."
  fi
  echo
  echo "In the Platform UI ($JFROG_PLATFORM_URL):"
  echo "  • Artifactory → Packages/Artifacts → ${DOCKER_REPO:-<docker repo>} → $IMAGE_NAME → open the Xray scan tab"
  echo "  • Compare layer/package CVEs with applicability from Container Contextual Analysis"
  echo "  • Contrast with the source scan from ./demo-source.sh"
}

run_step() {
  case "$1" in
    build)
      build_image
      ;;
    secrets)
      section "Container scan — Secrets (shift-right vs IDE)"
      echo "The GitHub token under lib/runtime/ exists only in the image; a source scan won't find it."
      scan --secrets
      echo "Side-by-side comparison with the source scan: ./demo-secrets-contrast.sh"
      ;;
    sca)
      section "Container scan — SCA + Contextual Analysis + Secrets"
      echo "Container Contextual Analysis traces npm dependencies inside the image filesystem."
      scan --sca --secrets
      ;;
    sca-noca)
      section "Container scan — SCA without Contextual Analysis"
      scan --sca --without-contextual-analysis
      ;;
    push)
      push_image
      ;;
  esac
}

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

menu_add build    "Build the image"
menu_add secrets  "Container scan: Secrets (image-only GitHub token)"
menu_add sca      "Container scan: SCA + Contextual Analysis + Secrets"
menu_add sca-noca "Container scan: SCA without Contextual Analysis"
menu_add push     "Push the image to Artifactory${DOCKER_REPO:+ ($DOCKER_REPO)}"

menu_run run_step "$@"
