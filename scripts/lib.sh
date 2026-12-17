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
DOCKER_CA_CERT_FILE="${DOCKER_CA_CERT_FILE:-}"
DOCKER_DEPS_FROM_HOST="${DOCKER_DEPS_FROM_HOST:-}"

PROJECT_ARGS=()
if [ -n "$JF_PROJECT" ]; then
  PROJECT_ARGS=("--project=$JF_PROJECT")
fi

# npm 11 rejects `prefix` in a project .npmrc. `jf npm` and `jf audit` build
# that file from `npm config list`, and Homebrew Node always reports a prefix,
# so the install fails with "config prefix cannot be changed from project
# config". Strip the line before npm reads the file.
# `npm_config_devdir` (set by some editors) is only a warning; drop it too.
unset npm_config_devdir NPM_CONFIG_DEVDIR

_jas_real_npm="$(command -v npm 2>/dev/null || true)"
if [ -n "$_jas_real_npm" ]; then
  _jas_npm_bin="$DEMO_ROOT/.cache/bin"
  mkdir -p "$_jas_npm_bin"
  cat > "$_jas_npm_bin/npm" <<EOF
#!/bin/bash
if [ -f .npmrc ] && grep -q -E '^[[:space:]]*prefix[[:space:]]*=' .npmrc; then
  _tmp=\$(mktemp)
  grep -v -E '^[[:space:]]*prefix[[:space:]]*=' .npmrc > "\$_tmp" && mv "\$_tmp" .npmrc
fi
exec $(printf '%q' "$_jas_real_npm") "\$@"
EOF
  chmod +x "$_jas_npm_bin/npm"
  export PATH="$_jas_npm_bin:$PATH"
fi
unset _jas_real_npm _jas_npm_bin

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

# ── scan menu ────────────────────────────────────────────────────────────────
# A script registers its steps with menu_add <key> <label>, defines a function
# that runs one step given its key, then calls:
#
#   menu_run <step-function> "$@"
#
# Behaviour:
#   ./script.sh                 interactive menu; repeats until you quit
#   ./script.sh sast secrets    run just those steps (keys or menu numbers)
#   ./script.sh all             run every step in order, pausing between them
#   DEMO_NO_PAUSE=1 ./script.sh run every step with no prompts (CI-friendly)
MENU_KEYS=()
MENU_LABELS=()

menu_add() {
  MENU_KEYS+=("$1")
  MENU_LABELS+=("$2")
}

menu_keys_csv() {
  local i=0 n=${#MENU_KEYS[@]} out=""
  while [ "$i" -lt "$n" ]; do
    out="${out:+$out, }${MENU_KEYS[$i]}"
    i=$((i + 1))
  done
  printf '%s' "$out"
}

# Resolve a typed number or key to a step key (or "all"). Returns 1 if unknown.
_menu_key_for() {
  local answer="$1" i=0 n=${#MENU_KEYS[@]}
  case "$answer" in
    a|A|all) printf 'all'; return 0 ;;
  esac
  while [ "$i" -lt "$n" ]; do
    if [ "$answer" = "${MENU_KEYS[$i]}" ] || [ "$answer" = "$((i + 1))" ]; then
      printf '%s' "${MENU_KEYS[$i]}"
      return 0
    fi
    i=$((i + 1))
  done
  return 1
}

menu_print() {
  local i=0 n=${#MENU_KEYS[@]}
  echo
  echo "Which would you like to run?"
  echo
  while [ "$i" -lt "$n" ]; do
    printf '  %d) %-9s %s\n' "$((i + 1))" "${MENU_KEYS[$i]}" "${MENU_LABELS[$i]}"
    i=$((i + 1))
  done
  printf '  a) %-9s %s\n' "all" "Every step above, in order, pausing between them"
  printf '  q) %-9s\n' "quit"
  echo
}

menu_all() {
  local step_fn="$1" i=0 n=${#MENU_KEYS[@]}
  while [ "$i" -lt "$n" ]; do
    "$step_fn" "${MENU_KEYS[$i]}"
    i=$((i + 1))
    if [ "$i" -lt "$n" ]; then pause; fi
  done
}

menu_run() {
  local step_fn="$1" arg key answer
  shift

  if [ "$#" -gt 0 ]; then
    for arg in "$@"; do
      key="$(_menu_key_for "$arg")" || die "Unknown choice '$arg'. Valid choices: $(menu_keys_csv), all"
      if [ "$key" = "all" ]; then menu_all "$step_fn"; else "$step_fn" "$key"; fi
    done
    return 0
  fi

  if [ "${DEMO_NO_PAUSE:-}" = "1" ]; then
    menu_all "$step_fn"
    return 0
  fi

  while true; do
    menu_print
    read -r -p "Choice: " answer || { echo; break; }
    case "$answer" in
      q|Q|quit|exit) break ;;
      "") continue ;;
    esac
    if key="$(_menu_key_for "$answer")"; then
      if [ "$key" = "all" ]; then
        menu_all "$step_fn" || warn "A step exited with an error; see output above."
      else
        "$step_fn" "$key" || warn "'$key' exited with an error; see output above."
      fi
    else
      warn "Not a valid choice: $answer"
    fi
  done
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
