#!/usr/bin/env bash
# Finishes a Renovate update to nixos/ (run by .github/workflows/nix.yml on
# renovate/* branches). Renovate can bump a version in a .nix file but not the
# fixed-output hash next to it, nor flake.lock after it edits a flake input.
set -euo pipefail
cd "$(dirname "$0")/.."

# version = "..." on the first such line after the line containing $2
version_after() {
  awk -v m="$2" 'index($0, m) { f = 1; next }
    f && /version = "/ { match($0, /"[^"]+"/); print substr($0, RSTART + 1, RLENGTH - 2); exit }' "$1"
}

# replace the first hash = "..." after the line containing $2 with $3
set_hash_after() {
  awk -v m="$2" -v h="$3" 'index($0, m) { f = 1 }
    f && /hash = "/ { sub(/hash = "[^"]*"/, "hash = \"" h "\""); f = 0 }
    { print }' "$1" >"$1.tmp"
  mv "$1.tmp" "$1"
}

# pin <file> <renovate comment marker> <url, @V@ = version>
pin() {
  local v url
  v=$(version_after "$1" "$2")
  url=${3//@V@/$v}
  set_hash_after "$1" "$2" "$(nix store prefetch-file --json "$url" | jq -r .hash)"
}

pin nixos/lib/k3s.nix depName=fluxcd/flux2 "https://github.com/fluxcd/flux2/releases/download/v@V@/install.yaml"
pin nixos/lib/k3s.nix depName=cilium "https://helm.cilium.io/cilium-@V@.tgz"

# relock inputs whose url changed in flake.nix (others stay as locked)
nix flake lock ./nixos
