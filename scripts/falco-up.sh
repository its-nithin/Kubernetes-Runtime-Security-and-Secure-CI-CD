#!/usr/bin/env bash
# Install Falco with this project's rules. Run cluster-up.sh first.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$PWD/.tools:$PATH"
k() { kubectl --context kind-runtime-security "$@"; }

k create namespace falco --dry-run=client -o yaml | k apply -f -
k -n falco create configmap falco-custom-rules \
  --from-file=falco/custom_rules.yaml --dry-run=client -o yaml | k apply -f -
k apply -f falco/falco.yaml
if ! k -n falco rollout status daemonset/falco --timeout=150s; then
  k -n falco describe pods | tail -30
  k -n falco logs -l app=falco --tail=30 --prefix
  exit 1
fi
