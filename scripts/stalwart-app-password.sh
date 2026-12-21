#!/usr/bin/env bash
# Give the paperless@ inbox a new Stalwart app password and store it in
# kubernetes/apps/mcnug/paperless/paperless/mail.sops.yaml. Stalwart generates
# app passwords and shows them once, so this is the one part of the inbox that
# can't come from git. Old app passwords keep working until deleted in the web
# admin. Commit the sops file afterwards; paperless-mail picks it up.
#   scripts/stalwart-app-password.sh
set -euo pipefail
cd "$(dirname "$0")/.."

export KUBECONFIG=${KUBECONFIG:-$PWD/kubeconfig}
admin=kubernetes/apps/mcnug/mail/stalwart/admin.sops.yaml
out=kubernetes/apps/mcnug/paperless/paperless/mail.sops.yaml
domain=$(sops decrypt --extract '["stringData"]["DOMAIN"]' kubernetes/clusters/mcnug/cluster-settings.sops.yaml)

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"; kill "$pf" 2>/dev/null || true' EXIT
umask 077
kubectl -n mail port-forward svc/stalwart 18080:8080 >/dev/null 2>&1 &
pf=$!
sleep 3

printf 'user = "%s:%s"\n' \
  "$(sops decrypt --extract '["stringData"]["STALWART_USER"]' "$admin")" \
  "$(sops decrypt --extract '["stringData"]["STALWART_PASSWORD"]' "$admin")" >"$tmp/curlrc"
jmap() {
  curl -fsS -K "$tmp/curlrc" -H 'Content-Type: application/json' http://127.0.0.1:18080/jmap -d "$1"
}

account=$(jmap '{"using":["urn:ietf:params:jmap:core","urn:stalwart:jmap"],"methodCalls":[
  ["x:Account/query",{"filter":{"text":"paperless"}},"0"],
  ["x:Account/get",{"#ids":{"resultOf":"0","name":"x:Account/query","path":"/ids"},"properties":["name"]},"1"]]}' |
  jq -r '.methodResponses[1][1].list[] | select(.name == "paperless") | .id')

# as the recovery admin, on the paperless account's behalf
jmap "$(jq -n --arg a "$account" '{using: ["urn:ietf:params:jmap:core", "urn:stalwart:jmap"], methodCalls: [
  ["x:AppPassword/set", {accountId: $a, create: {p: {description: "paperless-ngx IMAP", permissions: {"@type": "Inherit"}, allowedIps: {}}}}, "0"]]}')" |
  jq -r '.methodResponses[0][1].created.p.secret' >"$tmp/secret"

jq -n --arg u "paperless@$domain" --rawfile p "$tmp/secret" \
  '{apiVersion: "v1", kind: "Secret", metadata: {name: "paperless-mail", namespace: "paperless"},
    stringData: {IMAP_USERNAME: $u, IMAP_PASSWORD: ($p | rtrimstr("\n"))}}' >"$tmp/secret.json"
sops encrypt --filename-override "$out" --input-type json --output-type yaml "$tmp/secret.json" >"$tmp/encrypted.yaml"
mv "$tmp/encrypted.yaml" "$out"
echo "new app password stored in $out"
