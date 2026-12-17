#!/usr/bin/env bash
# Shared helpers for the JAS demo scripts. Source this file; do not execute it.
#
# Reads settings from ./demo.env (see demo.env.example) and exposes:
#   resolve_server      -> JF_SERVER_ID, JFROG_PLATFORM_URL   (verifies connectivity)
#   check_repo REPO TYPE
#   resolve_image       -> IMAGE
#   PROJECT_ARGS        -> optional --project=<key> for jf audit / jf docker scan
#
# Written for bash 3.2+ (macOS default) — no associative arrays or mapfile.

DEMO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [ -f "$DEMO_ROOT/demo.env" ]; then
  set -a
  # shellcheck disable=SC1091
  . "$DEMO_ROOT/demo.env"
  set +a
fi

JF_SERVER_ID="${JF_SERVER_ID:-}"
JFROG_URL="${JFROG_URL:-}"
NPM_REPO="${NPM_REPO:-}"
DOCKER_REPO="${DOCKER_REPO:-}"
IMAGE_NAME="${IMAGE_NAME:-jas-npm-demo}"
IMAGE_TAG="${IMAGE_TAG:-1.0.0}"
DOCKER_REGISTRY_HOST="${DOCKER_REGISTRY_HOST:-}"
DOCKER_IMAGE="${DOCKER_IMAGE:-}"
JF_PROJECT="${JF_PROJECT:-}"
BUILD_NAME="${BUILD_NAME:-jas-npm-demo}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
DOCKER_NPM_REGISTRY="${DOCKER_NPM_REGISTRY:-}"
DOCKER_NPMRC_FILE="${DOCKER_NPMRC_FILE:-}"

PROJECT_ARGS=()
if [ -n "$JF_PROJECT" ]; then
  PROJECT_ARGS=("--project=$JF_PROJECT")
fi

# ── output helpers ───────────────────────────────────────────────────────────
info() { printf '  %s\n' "$*"; }
warn() { printf '  WARNING: %s\n' "$*" >&2; }
die()  { printf '\nERROR: %s\n' "$*" >&2; exit 1; }

section() {
  echo
  echo "══════════════════════════════════════════════════════════════"
  echo "  $1"
  echo "══════════════════════════════════════════════════════════════"
  echo
}

pause() {
  if [ "${DEMO_NO_PAUSE:-}" != "1" ]; then
    read -r -p "Press Enter to continue… "
  fi
}

require_cmd() {
  # require_cmd <command> <hint>
  command -v "$1" >/dev/null 2>&1 || die "'$1' is not installed or not on PATH. $2"
}

# ── configuration checks ─────────────────────────────────────────────────────
is_placeholder() {
  case "$1" in
    ""|my-npm-virtual|my-docker-local|*YOUR-INSTANCE*) return 0 ;;
    *) return 1 ;;
  esac
}

require_npm_repo() {
  if is_placeholder "$NPM_REPO"; then
    die "NPM_REPO is not set. Copy demo.env.example to demo.env and set NPM_REPO to your npm repository."
  fi
}

require_docker_repo() {
  if [ -n "$DOCKER_IMAGE" ]; then return 0; fi
  if is_placeholder "$DOCKER_REPO"; then
    die "DOCKER_REPO is not set. Set DOCKER_REPO (or DOCKER_IMAGE) in demo.env."
  fi
}

# ── JFrog CLI server ─────────────────────────────────────────────────────────
default_server_id() {
  jf c show 2>/dev/null | awk '/^Server ID:/ {id=$3} /^Default:/ && $2=="true" {print id}'
}

resolve_server() {
  require_cmd jf "Install the JFrog CLI: https://jfrog.com/getcli/"

  local id="$JF_SERVER_ID"

  if [ -n "$id" ] && jf c show "$id" >/dev/null 2>&1; then
    :
  elif [ -n "${JFROG_ACCESS_TOKEN:-}" ] && ! is_placeholder "$JFROG_URL"; then
    id="${id:-jas-demo}"
    info "Registering JFrog CLI server '$id' for $JFROG_URL"
    jf c add "$id" --url="$JFROG_URL" --access-token="$JFROG_ACCESS_TOKEN" \
      --interactive=false --overwrite >/dev/null \
      || die "Could not register JFrog CLI server '$id'. Check JFROG_URL and JFROG_ACCESS_TOKEN."
  elif [ -z "$id" ]; then
    id="$(default_server_id)"
    [ -n "$id" ] || die "No JFrog CLI server is configured. Run 'jf c add' (or 'jf login'), or set JFROG_URL and export JFROG_ACCESS_TOKEN. See demo.env.example."
  else
    die "JFrog CLI server '$id' is not configured. Run 'jf c show' to list servers, or 'jf c add $id --url=<platform URL>' to create it."
  fi

  JF_SERVER_ID="$id"
  JFROG_PLATFORM_URL="$(jf c show "$id" | awk '/^JFrog Platform URL:/ {print $4}')"
  JFROG_PLATFORM_URL="${JFROG_PLATFORM_URL%/}"

  jf rt ping --server-id="$id" >/dev/null 2>&1 \
    || die "Cannot reach Artifactory using JFrog CLI server '$id' ($JFROG_PLATFORM_URL). Check network/VPN and credentials: jf rt ping --server-id=$id"

  export JF_SERVER_ID JFROG_PLATFORM_URL
}

print_server() {
  echo "JFrog server ID:  $JF_SERVER_ID"
  echo "Platform URL:     $JFROG_PLATFORM_URL"
  if [ -n "$JF_PROJECT" ]; then echo "JFrog project:    $JF_PROJECT"; fi
}

# check_repo <repo-key> <expected-package-type>
# Hard-fails if the repo does not exist or has a different package type.
# Only warns when the repo config can't be read (e.g. non-admin user).
check_repo() {
  local repo="$1" expected="$2" out
  out="$(jf rt curl -sS -XGET "/api/repositories/$repo" --server-id="$JF_SERVER_ID" 2>&1 || true)"

  if printf '%s' "$out" | grep -q '"packageType"'; then
    if printf '%s' "$out" | grep -q "\"packageType\" *: *\"$expected\""; then
      info "Repository '$repo' OK ($expected)"
    else
      die "Repository '$repo' exists but is not a '$expected' repository."
    fi
  elif printf '%s' "$out" | grep -Eq '"status" *: *(400|404)'; then
    die "Repository '$repo' was not found on $JFROG_PLATFORM_URL. Check the name in demo.env."
  else
    warn "Could not verify repository '$repo' (insufficient permissions to read its config?). Continuing."
  fi
}

# ── Docker image reference ───────────────────────────────────────────────────
resolve_image() {
  if [ -n "$DOCKER_IMAGE" ]; then
    IMAGE="$DOCKER_IMAGE"
    return 0
  fi
  require_docker_repo
  local host="$DOCKER_REGISTRY_HOST"
  if [ -z "$host" ]; then
    host="${JFROG_PLATFORM_URL#*://}"
    host="${host%%/*}"
  fi
  IMAGE="$host/$DOCKER_REPO/$IMAGE_NAME:$IMAGE_TAG"
}
