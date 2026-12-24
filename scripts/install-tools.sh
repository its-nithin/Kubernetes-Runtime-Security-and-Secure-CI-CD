#!/usr/bin/env bash
# Install the scanners into .tools/, pinned by version and SHA-256.
# A checksum in this repo still protects us if a release is replaced upstream,
# which is how the March 2026 Trivy compromise (GHSA-69fq-xp46-6x23) spread.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .tools

install_tool() {
  local name=$1 url=$2 sha=$3 tmp
  tmp=$(mktemp -d)
  curl -fsSL --retry 3 -o "$tmp/a.tgz" "$url"
  echo "$sha  $tmp/a.tgz" | sha256sum -c --quiet -
  tar -xzf "$tmp/a.tgz" -C .tools "$name"
  rm -rf "$tmp"
}

GH=https://github.com
install_tool trivy "$GH/aquasecurity/trivy/releases/download/v0.69.3/trivy_0.69.3_Linux-64bit.tar.gz" \
  1816b632dfe529869c740c0913e36bd1629cb7688bd5634f4a858c1d57c88b75
install_tool gitleaks "$GH/gitleaks/gitleaks/releases/download/v8.30.1/gitleaks_8.30.1_linux_x64.tar.gz" \
  551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb
