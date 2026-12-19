#!/usr/bin/env bash
# This repo is PUBLIC. Refuse any commit that could leak a secret.
# Runs from .githooks/pre-commit; run it by hand with `just check-secrets`.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

command -v gitleaks >/dev/null || { echo "check-secrets: gitleaks missing, commit from inside 'nix develop ./metal'" >&2; exit 1; }

fail=0
bad() { echo "check-secrets: $*" >&2; fail=1; }

# 1. known secret patterns in the staged diff
gitleaks git --staged --no-banner --redact --log-level warn . || bad "gitleaks found a secret in the staged changes"

# 2. raw key material, whatever gitleaks thinks
added=$(git diff --cached -U0 --no-color | grep -E '^\+' || true)
if grep -qE 'AGE-SECRET-KEY-1[0-9A-Z]{58}|-----BEGIN [A-Z ]*PRIVATE KEY-----|tskey-(auth|client|api)-[A-Za-z0-9]{8,}' <<<"$added"; then
  bad "private key material is staged"
fi

while IFS= read -r f; do
  # 3. files that must never be committed
  case "$f" in
    *kubeconfig* | *.agekey | *.dec.yaml | *.dec.json | *.pem | *.key | *.p12 | *.tfstate* | */tfplan | \
      */id_rsa* | */id_ed25519* | */id_ecdsa* | .env | *.env)
      bad "forbidden file staged: $f"
      ;;
  esac

  # 4. sops files must be fully encrypted
  case "$f" in
    .sops.yaml) ;; # sops config (public keys only)
    metal/secrets/*.yaml | *.sops.yaml | *.sops.yml)
      git show ":$f" | python3 -c '
import re, sys
f = sys.argv[1]
lines = sys.stdin.read().splitlines()
if not any(l.startswith("sops:") for l in lines):
    sys.exit(f"{f}: no sops metadata, file is not encrypted")
# fully encrypted files: every value must be ENC[...]
host_secret = f.startswith(("metal/secrets/", "terraform/"))
in_sops = in_data = False
for l in lines:
    if not l.strip() or l.lstrip().startswith("#"):
        continue
    top = not l[0].isspace()
    if top:
        in_sops = l.startswith("sops:")
        in_data = bool(re.match(r"^(data|stringData):", l))
    if in_sops:
        continue
    m = re.match(r"^(\s*)([^:\s][^:]*):\s*(\S.*)?$", l)
    if not m or m.group(3) is None:
        continue
    secret = host_secret or (in_data and not top)
    if secret and not m.group(3).startswith("ENC["):
        sys.exit(f"{f}: plaintext value for {m.group(2).strip()!r}")
' "$f" || bad "$f is not fully sops-encrypted"
      ;;
  esac
done < <(git diff --cached --name-only --diff-filter=ACMR)

exit $fail
