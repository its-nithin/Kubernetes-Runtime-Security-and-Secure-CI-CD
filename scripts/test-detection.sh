#!/usr/bin/env bash
# Run safe, simulated attacks and prove that each one raises its Falco alert.
# Every attack carries a random marker, so an old alert cannot pass the test.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$PWD/.tools:$PATH"
k() { kubectl --context kind-runtime-security "$@"; }
fail=0
start=$(date -u +%Y-%m-%dT%H:%M:%SZ)
token=/var/run/secrets/kubernetes.io/serviceaccount/token

alerts() { # rule: prints matching alerts since the test started
  k -n falco logs -l app=falco --tail=-1 --since-time="$start" \
    | grep '^{' | grep -F "\"rule\":\"$1\"" || true
}
expect_alert() { # label rule marker
  local found
  for _ in $(seq 15); do
    found=$(alerts "$2" | grep -F "$3" | head -1) || true
    if [ -n "$found" ]; then
      echo "PASS  detected: $1"
      python3 -c "import json,sys; a=json.loads(sys.argv[1]); print('      ', a['priority'] + ':', a['output'][:230])" "$found"
      return
    fi
    sleep 1
  done
  echo "FAIL  no alert: $1"; fail=1
}
attack() { # namespace pod command  (some attacks exit non-zero by design)
  k -n "$1" exec "$2" -- sh -c "$3" >/dev/null 2>&1 || true
}

ns=attack-lab
k delete namespace $ns --ignore-not-found >/dev/null
k create namespace $ns >/dev/null
trap 'k delete namespace $ns --wait=false >/dev/null' EXIT
# An ordinary pod running as root, as many real workloads still do.
k -n $ns run victim --image=demo-api:0.1.0 --labels=demo-api-client=true \
  --overrides='{"spec":{"securityContext":{"runAsUser":0}}}' >/dev/null
k -n $ns wait pod/victim --for=condition=Ready --timeout=60s >/dev/null
app=$(k -n demo get pod -l app=demo-api -o jsonpath='{.items[0].metadata.name}')
svc=$(k -n demo get service demo-api -o jsonpath='{.spec.clusterIP}')

echo "-- Normal use"
k -n $ns exec victim -- python -c "
import urllib.request
for _ in range(20): urllib.request.urlopen('http://$svc/').read()"
sleep 5
if [ -z "$(alerts 'Unexpected process in demo-api')" ]; then
  echo "PASS  quiet: 20 normal requests to the app raise no alert"
else
  echo "FAIL  normal requests raised an alert"; alerts 'Unexpected process in demo-api'; fail=1
fi

echo "-- Simulated attacks"
m="mark-$RANDOM$RANDOM"
attack demo "$app" "id; echo $m-shell"
expect_alert "shell opened in the app container" "Unexpected process in demo-api" "$m-shell"
attack $ns victim "cat /etc/shadow /$m-shadow"
expect_alert "password file read" "Read sensitive file untrusted" "$m-shadow"
attack $ns victim "cat $token /$m-token"
expect_alert "Kubernetes credentials read" "Service account token read" "$m-token"
attack $ns victim "cp /bin/busybox /tmp/busybox; /tmp/busybox echo $m-dropped"
expect_alert "new program dropped and run" "Drop and execute new binary in container" "$m-dropped"

exit "$fail"
