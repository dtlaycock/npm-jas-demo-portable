#!/usr/bin/env bash
# One-time setup: check prerequisites, bind this project to YOUR Artifactory npm
# repository, and install dependencies through it.
#
#   cp demo.env.example demo.env   # edit first
#   ./setup.sh
#
# Writes .jfrog/projects/npm.yaml (repo + server ID only — no credentials).
set -euo pipefail

# shellcheck source=scripts/lib.sh
. "$(cd "$(dirname "$0")" && pwd)/scripts/lib.sh"

cd "$DEMO_ROOT"

section "Prerequisites"
require_cmd node "Install Node.js 18+: https://nodejs.org/"
require_cmd npm  "npm ships with Node.js."
require_cmd jf   "Install the JFrog CLI: https://jfrog.com/getcli/"
info "node $(node --version), npm $(npm --version), $(jf --version)"
if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  info "docker: available (container demo supported)"
else
  info "docker: not available — the container part of the demo will be skipped"
fi

section "JFrog connection"
require_npm_repo
resolve_server
print_server
check_repo "$NPM_REPO" npm

section "Bind project to npm repository '$NPM_REPO'"
jf npm-config \
  --repo-resolve="$NPM_REPO" \
  --server-id-resolve="$JF_SERVER_ID"
info "Wrote .jfrog/projects/npm.yaml"

section "Install dependencies via Artifactory"
# 'jf npm install' resolves through the repo above without writing credentials
# into .npmrc. The lockfile references registry.npmjs.org; npm transparently
# swaps in your repository's host.
jf npm install

echo
echo "Setup complete."
echo
echo "Next steps:"
echo "  • VS Code:  code .   then JFrog tab → sign in to $JFROG_PLATFORM_URL → Scan   (see IDE-WALKTHROUGH.md)"
echo "  • CLI:      ./demo-source.sh        (menu of jf audit scans)"
echo "  • Container: ./demo-docker.sh       (menu; needs Docker; set DOCKER_REPO in demo.env)"
