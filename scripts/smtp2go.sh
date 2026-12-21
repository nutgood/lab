#!/usr/bin/env bash
# Make SMTP2GO match the repo (there's no Terraform provider for it): every
# mail domain in cluster-settings (DOMAIN, MAIL_DOMAIN_2, MAIL_DOMAIN_3) is a
# sender domain, verified once terraform/mx.tf has published its CNAMEs, and
# the SMTP user Stalwart relays through exists with the password in
# kubernetes/apps/mcnug/mail/stalwart/smtp2go.sops.yaml. Safe to rerun; prints
# no domain, user or secret.
#   scripts/smtp2go.sh
set -euo pipefail
cd "$(dirname "$0")/.."

settings=kubernetes/clusters/mcnug/cluster-settings.sops.yaml
creds=kubernetes/apps/mcnug/mail/stalwart/smtp2go.sops.yaml
key=$(sops decrypt --extract '["SMTP2GO_API_KEY"]' terraform/secrets.sops.yaml)

api() {
  curl -fsS -X POST "https://api.smtp2go.com/v3/$1" -H "Content-Type: application/json" \
    -H "X-Smtp2go-Api-Key: $key" -d "$2"
}

existing=$(api domain/view '{}' | jq -r '.data.domains[].domain.fulldomain')
n=0
for var in DOMAIN MAIL_DOMAIN_2 MAIL_DOMAIN_3; do
  n=$((n + 1))
  domain=$(sops decrypt --extract "[\"stringData\"][\"$var\"]" "$settings")
  body=$(jq -n --arg d "$domain" '{domain: $d}')
  if ! grep -qxF "$domain" <<<"$existing"; then
    api domain/add "$(jq -n --arg d "$domain" '{domain: $d, auto_verify: false}')" >/dev/null
    echo "domain $n ($var): added"
  fi
  api domain/verify "$body" | jq -r --arg v "$var" --arg n "$n" \
    '.data.domains[0].domain | "domain \($n) (\($v)): dkim \(.dkim_verified), return path \(.rpath_verified)"'
done

user=$(sops decrypt --extract '["stringData"]["SMTP2GO_USERNAME"]' "$creds")
if api users/smtp/view '{}' | jq -e --arg u "$user" '.data.results | any(.username == $u)' >/dev/null; then
  echo "smtp user: present"
else
  sops decrypt --extract '["stringData"]["SMTP2GO_PASSWORD"]' "$creds" |
    jq -Rs --arg u "$user" '{username: $u, email_password: ., description: "Stalwart relay (nutgood/lab)"}' |
    api users/smtp/add "$(cat)" >/dev/null
  echo "smtp user: created"
fi
