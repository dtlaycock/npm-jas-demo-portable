#!/usr/bin/env bash
# Source-code JAS walkthrough using `jf audit`.
# Run ./setup.sh first. Set DEMO_NO_PAUSE=1 to run without prompts.
set -euo pipefail

# shellcheck source=scripts/lib.sh
. "$(cd "$(dirname "$0")" && pwd)/scripts/lib.sh"

cd "$DEMO_ROOT"

section "Source scan — environment check"
resolve_server
print_server
echo "Project:          $DEMO_ROOT"
[ -d node_modules ] || die "node_modules is missing. Run ./setup.sh first."
pause

section "SCA + Contextual Analysis (third-party CVEs with applicability)"
echo "Look for lodash/axios CVEs and applicability verdicts (Applicable / Not Applicable / Not Covered)."
jf audit --npm --sca --vuln --server-id="$JF_SERVER_ID" --fail=false ${PROJECT_ARGS[@]+"${PROJECT_ARGS[@]}"}
pause

section "SCA without Contextual Analysis (noise comparison)"
jf audit --npm --sca --without-contextual-analysis --vuln --server-id="$JF_SERVER_ID" --fail=false ${PROJECT_ARGS[@]+"${PROJECT_ARGS[@]}"}
pause

section "SAST (first-party code)"
echo "Look for path traversal, eval, command injection, SSRF, XSS in src/app.js."
jf audit --npm --sast --server-id="$JF_SERVER_ID" --fail=false ${PROJECT_ARGS[@]+"${PROJECT_ARGS[@]}"}
pause

section "Secrets detection"
echo "Look for AWS keys, Slack token, DB password and Stripe URL credentials in src/config.js."
echo "The GitHub token is NOT in source — it only exists inside the container image."
jf audit --npm --secrets --server-id="$JF_SERVER_ID" --fail=false ${PROJECT_ARGS[@]+"${PROJECT_ARGS[@]}"}
pause

section "IaC misconfigurations"
echo "Look for public S3 ACL, open security group, public RDS in infra/main.tf."
jf audit --npm --iac --server-id="$JF_SERVER_ID" --fail=false ${PROJECT_ARGS[@]+"${PROJECT_ARGS[@]}"}
pause

section "Full source Advanced Security scan"
jf audit --npm --sca --sast --secrets --iac --vuln --server-id="$JF_SERVER_ID" --fail=false ${PROJECT_ARGS[@]+"${PROJECT_ARGS[@]}"}

echo
echo "Source scan complete."
echo "Platform: $JFROG_PLATFORM_URL"
