#!/usr/bin/env bash
# Usage: install-tools.sh [scanners|cluster]   (default: scanners)
# Install tools into .tools/, pinned by version and SHA-256.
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

install_binary() {
  local name=$1 url=$2 sha=$3
  curl -fsSL --retry 3 -o ".tools/$name.part" "$url"
  echo "$sha  .tools/$name.part" | sha256sum -c --quiet -
  chmod +x ".tools/$name.part"
  mv ".tools/$name.part" ".tools/$name"
}

GH=https://github.com
case "${1:-scanners}" in
cluster)
  install_binary kind "$GH/kubernetes-sigs/kind/releases/download/v0.33.0/kind-linux-amd64" \
    aee6151561422756b764a4ae28e7f44cda5af5a9eead3cc9985112b1de8d8e0d
  install_binary kubectl https://dl.k8s.io/release/v1.37.4/bin/linux/amd64/kubectl \
    dbb78632a3ce9f64c5dbe98bf4200d3063ef67f806745cdf95caf0e1497f4ca8
  exit ;;
scanners) ;;
*) echo "usage: $0 [scanners|cluster]" >&2; exit 2 ;;
esac

install_tool trivy "$GH/aquasecurity/trivy/releases/download/v0.69.3/trivy_0.69.3_Linux-64bit.tar.gz" \
  1816b632dfe529869c740c0913e36bd1629cb7688bd5634f4a858c1d57c88b75
install_tool gitleaks "$GH/gitleaks/gitleaks/releases/download/v8.30.1/gitleaks_8.30.1_linux_x64.tar.gz" \
  551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb
