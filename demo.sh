#!/usr/bin/env bash
# Entry point for the JFrog Advanced Security demo.
# Primary path: open this folder in VS Code — see IDE-WALKTHROUGH.md
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"

usage() {
  cat <<'EOF'
Usage: ./demo.sh [mode] [steps...]

  ide      print where to start for the VS Code walkthrough (default)
  source   source scans (jf audit). Menu, or name steps:
             sca sca-noca sast secrets iac full all
  docker   container build / scan / push (needs Docker). Menu, or name steps:
             build secrets sca sca-noca push all
  audit    one non-interactive full scan: SCA + SAST + Secrets + IaC
  sca      one non-interactive SCA + Contextual Analysis scan
  all      every source scan, then every container step (no menus)

Examples:
  ./demo.sh source                 pick a source scan from a menu
  ./demo.sh source sast secrets    run just SAST and Secrets
  ./demo.sh docker build secrets   build the image, then scan it for secrets

Setup first:  cp demo.env.example demo.env  &&  ./setup.sh
EOF
}

run_audit() {
  # shellcheck source=scripts/lib.sh
  . "$HERE/scripts/lib.sh"
  cd "$DEMO_ROOT"
  resolve_server
  jf audit --npm "$@" --vuln --server-id="$JF_SERVER_ID" --fail=false ${PROJECT_ARGS[@]+"${PROJECT_ARGS[@]}"}
}

MODE="${1:-ide}"
if [ "$#" -gt 0 ]; then shift; fi

case "$MODE" in
  ide)
    echo "Open IDE-WALKTHROUGH.md for the VS Code walkthrough."
    echo "Quick start:  ./setup.sh  &&  code ."
    ;;
  source) exec "$HERE/demo-source.sh" "$@" ;;
  docker) exec "$HERE/demo-docker.sh" "$@" ;;
  audit)  run_audit --sca --sast --secrets --iac ;;
  sca)    run_audit --sca ;;
  all)
    "$HERE/demo-source.sh" all
    "$HERE/demo-docker.sh" all
    ;;
  -h|--help|help) usage ;;
  *) echo "Unknown mode: $MODE" >&2; usage >&2; exit 1 ;;
esac
