#!/usr/bin/env bash
# Prove that each gate blocks a deliberately bad input.
# Bad inputs are created in a temp folder so they never live in the repo.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fail=0

expect_blocked() {
  local label=$1 rc=0; shift
  "$here/scan.sh" "$@" >"$tmp/out" 2>&1 || rc=$?
  if [ "$rc" -eq 10 ]; then
    echo "PASS  blocked: $label"
  else
    echo "FAIL  not blocked (exit $rc): $label"; tail -20 "$tmp/out"; fail=1
  fi
}

# 1. A committed credential. Random, so it is not a real key.
git init -q "$tmp/secret"
rand=$(python3 -c "import random,string; print(''.join(random.choices(string.ascii_letters+string.digits,k=36)))")
echo "token = \"ghp_${rand}\"" > "$tmp/secret/settings.py"
git -C "$tmp/secret" add .
git -C "$tmp/secret" -c user.name=test -c user.email=test@example.com commit -qm "leak"
expect_blocked "leaked token" secrets "$tmp/secret"

# 2. A privileged pod.
mkdir "$tmp/config"
cat > "$tmp/config/pod.yaml" <<'YAML'
apiVersion: v1
kind: Pod
metadata: {name: bad}
spec:
  containers:
    - name: bad
      image: alpine:3.20
      securityContext: {privileged: true}
YAML
expect_blocked "privileged container" config "$tmp/config"

# 3. An old image with known, fixable vulnerabilities.
expect_blocked "vulnerable image" image python:3.8-alpine3.15

exit "$fail"
