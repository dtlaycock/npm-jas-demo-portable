#!/usr/bin/env bash
# Entry point for the JFrog Advanced Security demo.
# Primary path: open this folder in VS Code — see IDE-WALKTHROUGH.md
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"

usage() {
  cat <<'EOF'
Usage: ./demo.sh [mode]

  ide      print where to start for the VS Code walkthrough (default)
  source   guided jf audit walkthrough (SCA, SAST, Secrets, IaC)
  docker   build, scan and push the container image (needs Docker)
  audit    one non-interactive full scan: SCA + SAST + Secrets + IaC
  sca      one non-interactive SCA + Contextual Analysis scan
  all      source walkthrough, then docker

Setup first:  cp demo.env.example demo.env  &&  ./setup.sh
EOF
}

run_audit() {
  # shellcheck source=scripts/lib.sh
  . "$HERE/scripts/lib.sh"
  cd "$DEMO_ROOT"
  resolve_server
  jf audit --npm "$@" --server-id="$JF_SERVER_ID" --fail=false ${PROJECT_ARGS[@]+"${PROJECT_ARGS[@]}"}
}

MODE="${1:-ide}"
case "$MODE" in
  ide)
    echo "Open IDE-WALKTHROUGH.md for the VS Code walkthrough."
    echo "Quick start:  ./setup.sh  &&  code ."
    ;;
  source) exec "$HERE/demo-source.sh" ;;
  docker) exec "$HERE/demo-docker.sh" ;;
  audit)  run_audit --sca --sast --secrets --iac --vuln ;;
  sca)    run_audit --sca --vuln ;;
  all)
    "$HERE/demo-source.sh"
    "$HERE/demo-docker.sh"
    ;;
  -h|--help|help) usage ;;
  *) echo "Unknown mode: $MODE" >&2; usage >&2; exit 1 ;;
esac
