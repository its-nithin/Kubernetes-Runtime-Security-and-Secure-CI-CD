#!/usr/bin/env bash
# Create the local cluster, install Kyverno, and deploy the app and controls.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$PWD/.tools:$PATH"
ctx=(--context kind-runtime-security)

scripts/install-tools.sh cluster
if ! kind get clusters 2>/dev/null | grep -qx runtime-security; then
  kind create cluster --config cluster/kind.yaml --wait 120s
fi

curl -fsSL --retry 3 -o .tools/kyverno.yaml \
  https://github.com/kyverno/kyverno/releases/download/v1.20.0/install.yaml
echo "a93cbe980ce77142f6a5b2c0fdee72a2aaa7b1d0434116d2adbed1909dc9483e  .tools/kyverno.yaml" \
  | sha256sum -c --quiet -
# Server-side apply, because Kyverno's definitions exceed the client-side limit.
kubectl "${ctx[@]}" apply --server-side -f .tools/kyverno.yaml >/dev/null
kubectl "${ctx[@]}" -n kyverno wait deployment --all --for=condition=Available --timeout=240s
# Kyverno can report ready a moment before the cluster routes traffic to it.
for attempt in $(seq 30); do
  if kubectl "${ctx[@]}" apply -f policies/; then break; fi
  if [ "$attempt" -eq 30 ]; then echo "could not install the policies" >&2; exit 1; fi
  sleep 2
done

docker build -t demo-api:0.1.0 .
kind load docker-image demo-api:0.1.0 --name runtime-security
kubectl "${ctx[@]}" apply -f deploy/
kubectl "${ctx[@]}" -n demo rollout status deployment/demo-api --timeout=120s

# Policies take a few seconds to become active. Wait until each one refuses a bad pod.
wait_for_policy() {
  local name=$1 image=$2 overrides=$3 out
  for _ in $(seq 30); do
    out=$(kubectl "${ctx[@]}" run probe --dry-run=server --image="$image" \
      --overrides="$overrides" 2>&1) || true
    if grep -q "$name" <<<"$out"; then return; fi
    sleep 2
  done
  echo "policy $name did not become active: $out" >&2
  exit 1
}
wait_for_policy disallow-privileged demo-api:0.1.0 \
  '{"spec":{"containers":[{"name":"probe","image":"demo-api:0.1.0","securityContext":{"privileged":true}}]}}'
wait_for_policy disallow-host-access demo-api:0.1.0 '{"spec":{"hostPID":true}}'
wait_for_policy require-image-version demo-api:latest '{}'
echo "Cluster ready."
