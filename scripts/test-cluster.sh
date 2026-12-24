#!/usr/bin/env bash
# Prove that each cluster control refuses something bad and still allows the app.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$PWD/.tools:$PATH"
k() { kubectl --context kind-runtime-security "$@"; }
fail=0
pass() { echo "PASS  $1"; }
bad() { echo "FAIL  $1"; if [ -n "${2:-}" ]; then echo "$2"; fi; fail=1; }

# Each refusal must name the control under test, so a typo or an outage
# cannot be mistaken for a working policy.
expect_refused() {
  local label=$1 reason=$2 out rc=0; shift 2
  out=$("$@" 2>&1) || rc=$?
  if [ "$rc" -ne 0 ] && grep -qF "$reason" <<<"$out"; then
    pass "refused: $label"
  else
    bad "not refused as expected (exit $rc): $label" "$out"
  fi
}
run_pod() { # namespace image overrides
  k -n "$1" run "bad-$RANDOM" --image="$2" --overrides="$3"
}

echo "-- Admission: Kyverno, in a namespace with no other protection"
k delete namespace clients --ignore-not-found >/dev/null
k create namespace clients >/dev/null
trap 'k delete namespace clients --wait=false >/dev/null' EXIT
img=demo-api:0.1.0
expect_refused "privileged container" "Privileged containers are not allowed" \
  run_pod clients $img '{"spec":{"containers":[{"name":"c","image":"demo-api:0.1.0","securityContext":{"privileged":true}}]}}'
expect_refused "host process access" "Sharing the host network, PID or IPC" \
  run_pod clients $img '{"spec":{"hostPID":true}}'
expect_refused "host folder mount" "Mounting host folders is not allowed" \
  run_pod clients $img '{"spec":{"volumes":[{"name":"h","hostPath":{"path":"/"}}]}}'
expect_refused "image tagged latest" "Images need a version tag" \
  run_pod clients demo-api:latest '{}'
expect_refused "privileged deployment" "Privileged containers are not allowed" \
  k -n clients apply -f - <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: bad}
spec:
  selector: {matchLabels: {app: bad}}
  template:
    metadata: {labels: {app: bad}}
    spec:
      containers:
        - {name: c, image: "demo-api:0.1.0", securityContext: {privileged: true}}
YAML

echo "-- Admission: Pod Security Standard in the demo namespace"
expect_refused "container that may run as root" "violates PodSecurity" run_pod demo $img '{}'

echo "-- A normal pod is still allowed"
k -n clients run friend --image=$img --labels=demo-api-client=true >/dev/null
k -n clients run stranger --image=$img >/dev/null
if k -n clients wait pod friend stranger --for=condition=Ready --timeout=60s >/dev/null; then
  pass "allowed: ordinary pods start"
else
  bad "ordinary pods did not start" "$(k -n clients describe pods | tail -20)"
fi
expect_refused "privileged debug container added to a running pod" "Privileged containers are not allowed" \
  k -n clients debug stranger --image=$img --profile=sysadmin

echo "-- Network isolation"
# Prints "open", or "timeout" when packets are dropped. Any other error is
# reported as it is, so a broken lookup does not count as isolation.
connect() { # namespace pod host port
  k -n "$1" exec "$2" -- python -c "
import socket
try:
    socket.create_connection(('$3', $4), 5).close(); print('open')
except TimeoutError: print('timeout')
except Exception as e: print(repr(e))" 2>&1
}
expect_net() { # label expected namespace pod host port
  local label=$1 want=$2 got; shift 2
  got=$(connect "$@") || true
  if [ "$got" = "$want" ]; then pass "$label"; else bad "$label (wanted $want)" "$got"; fi
}
svc=$(k -n demo get service demo-api -o jsonpath='{.spec.clusterIP}')
api=$(k -n default get service kubernetes -o jsonpath='{.spec.clusterIP}')
app=$(k -n demo get pod -l app=demo-api -o jsonpath='{.items[0].metadata.name}')
expect_net "allowed: labelled client reaches the app" open clients friend "$svc" 80
expect_net "blocked: unlabelled pod cannot reach the app" timeout clients stranger "$svc" 80
expect_net "allowed: ordinary pod reaches the Kubernetes API address" open clients stranger "$api" 443
expect_net "blocked: the app cannot reach the Kubernetes API address" timeout demo "$app" "$api" 443

echo "-- Deployer permissions"
expect_can() { # yes|no label kubectl-args...
  local want=$1 label=$2 got; shift 2
  got=$(k auth can-i "$@" --as=system:serviceaccount:demo:deployer 2>/dev/null) || true
  if [ "$got" = "$want" ]; then pass "$want: $label"; else bad "$label (wanted $want)" "$got"; fi
}
expect_can yes "update the app" update deployments.apps -n demo
expect_can no "read secrets" get secrets -n demo
expect_can no "open a shell in a pod" create pods/exec -n demo
expect_can no "deploy to another namespace" create deployments.apps -n clients
expect_can no "change security policies" delete validatingpolicies.policies.kyverno.io

exit "$fail"
