#!/usr/bin/env bash
# Usage: scan.sh secrets <git-repo> | config <dir> | image <image>
# Exit codes: 0 = clean, 10 = findings, anything else = the scanner itself failed.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
tools="$root/.tools"

case "${1:-}" in
  secrets) "$tools/gitleaks" git --no-banner --redact --exit-code 10 "$2" ;;
  config)  "$tools/trivy" config --quiet --severity HIGH,CRITICAL \
             --ignorefile "$root/.trivyignore.yaml" --exit-code 10 "$2" ;;
  image)   "$tools/trivy" image --quiet --scanners vuln --ignore-unfixed \
             --severity HIGH,CRITICAL --exit-code 10 "$2" ;;
  *) echo "usage: $0 secrets|config|image <target>" >&2; exit 2 ;;
esac
