#!/usr/bin/env bash
# Source-code JAS scans using `jf audit`. Run ./setup.sh first.
#
#   ./demo-source.sh                 pick a scan from a menu (repeat until you quit)
#   ./demo-source.sh sast secrets    run just those scans
#   ./demo-source.sh all             run every scan in order, pausing between them
#   DEMO_NO_PAUSE=1 ./demo-source.sh run every scan with no prompts
set -euo pipefail

# shellcheck source=scripts/lib.sh
. "$(cd "$(dirname "$0")" && pwd)/scripts/lib.sh"

cd "$DEMO_ROOT"

# --vuln prints the findings themselves. Without it, `--project` (JF_PROJECT in
# demo.env) switches jf audit to policy violations, which don't exist for SAST,
# secrets or IaC, so those scans would print nothing.
audit() {
  jf audit --npm "$@" --vuln --server-id="$JF_SERVER_ID" --fail=false ${PROJECT_ARGS[@]+"${PROJECT_ARGS[@]}"}
}

run_step() {
  case "$1" in
    sca)
      section "SCA + Contextual Analysis (third-party CVEs with applicability)"
      echo "Look for lodash/axios CVEs and applicability verdicts (Applicable / Not Applicable / Not Covered)."
      audit --sca
      ;;
    sca-noca)
      section "SCA without Contextual Analysis (noise comparison)"
      audit --sca --without-contextual-analysis
      ;;
    sast)
      section "SAST (first-party code)"
      echo "Look for path traversal, eval, command injection, SSRF, XSS in src/app.js."
      audit --sast
      ;;
    secrets)
      section "Secrets detection"
      echo "Look for AWS keys, Slack token, DB password and Stripe URL credentials in src/config.js."
      echo "The GitHub token is NOT in source — it only exists inside the container image."
      audit --secrets
      ;;
    iac)
      section "IaC misconfigurations"
      echo "Look for public S3 ACL, open security group, public RDS in infra/main.tf."
      audit --iac
      ;;
    full)
      section "Full source Advanced Security scan"
      audit --sca --sast --secrets --iac
      ;;
  esac
}

section "Source scan — environment check"
resolve_server
print_server
echo "Project:          $DEMO_ROOT"
[ -d node_modules ] || die "node_modules is missing. Run ./setup.sh first."

menu_add sca      "SCA + Contextual Analysis (lodash/axios CVEs with applicability)"
menu_add sca-noca "SCA without Contextual Analysis (compare the noise)"
menu_add sast     "SAST (first-party code in src/app.js)"
menu_add secrets  "Secrets (src/config.js)"
menu_add iac      "IaC (infra/main.tf)"
menu_add full     "Full scan: SCA + SAST + Secrets + IaC in one run"

menu_run run_step "$@"

echo
echo "Platform: $JFROG_PLATFORM_URL"
