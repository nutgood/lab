#!/usr/bin/env bash
# Run terraform in terraform/ with the credentials from terraform/secrets.sops.yaml
# in its environment (sops exec-env), after initialising the R2 backend:
#   scripts/tf.sh plan
#   scripts/tf.sh apply
# Decrypts with the admin age key locally, the terraform key (SOPS_AGE_KEY) in CI.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)/terraform"

args=$(printf '%q ' "$@")
# shellcheck disable=SC2016 # expanded by the shell sops exec-env starts
init='terraform init -input=false -backend-config="endpoints={s3=\"https://$CLOUDFLARE_ACCOUNT_ID.r2.cloudflarestorage.com\"}" >/dev/null'
exec sops exec-env secrets.sops.yaml "$init && exec terraform $args"
