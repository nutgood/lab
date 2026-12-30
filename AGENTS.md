# AGENTS.md

Homelab v2: NixOS hosts, a k3s cluster managed by Flux, and a Home Assistant OS
VM. See [README.md](README.md) for the layout and bootstrap chain.

Workloads that must stay private live in a second, private repo,
`nutgood/lab-private` (usually cloned next to this one, at `../lab-private`).
Flux applies its `apps/` to the same cluster through
`kubernetes/clusters/mcnug/private.yaml`. Add private apps there, following its
own `AGENTS.md`, and never here.

## THIS REPOSITORY IS PUBLIC. NEVER COMMIT OR PUSH A SECRET.

Everything committed here is published to the internet and stays in git history
forever. This rule has no exceptions: not for testing, not "temporarily", not
in a branch, a commit you plan to amend, a PR, or a comment.

Never commit, push, paste into an issue or PR, or print in output:

- passwords, tokens, API keys, auth keys (Tailscale, cloud, GitHub, etc.)
- private keys of any kind: SSH, age (`AGE-SECRET-KEY-...`), TLS, GPG
- the k3s token, kubeconfigs, Flux/age keys, Home Assistant credentials or backups
- decrypted sops output (`*.dec.yaml`) or anything written by `sops decrypt`
- real public hostnames or domains: reference them as `${DOMAIN}` (or similar)
  through `kubernetes/clusters/mcnug/cluster-settings.sops.yaml`
- personal data: names, emails, addresses, account IDs
- anything about the workloads in `lab-private`: app names, namespaces,
  hostnames. Only the repo's existence is public.

How secrets are handled here:

- Every secret lives in a sops-encrypted file: `nixos/secrets/*.yaml` for
  hosts, `kubernetes/**/*.sops.yaml` for Flux, `terraform/secrets.sops.yaml`
  for Terraform. Recipients are in `.sops.yaml`.
- Terraform reads every sensitive value from sops (`terraform/sops.tf`), never
  from variables or plain text. Its CI logs are public: keep anything
  identifying out of plain-text resource arguments.
- Edit with `sops <file>` in place. Never write decrypted content to a file
  inside the repo. If you need a temp file, put it outside the repo and delete
  it afterwards.
- Do not echo secret values in commands or output. When checking a secret,
  compare it or count its bytes; don't print it.
- `scripts/check-secrets.sh` runs as the pre-commit hook (gitleaks, sops
  encryption check, forbidden files, raw key material). Never bypass it
  (`--no-verify`, unsetting `core.hooksPath`). If it fails, fix the change.
- Before every push, run `just check-secrets` and review `git diff
  origin/main...HEAD` yourself.
- If a secret ever reaches a commit, stop and tell the user. Don't push. If it
  was already pushed, the secret is burned: it must be rotated, not just
  removed from history.

## Conventions

- Commits: conventional commit format, one line, no co-authors.
- `main` is live: comin deploys every host from it within a minute or so, and
  Flux reconciles the cluster from it. Only push what was evaluated
  (`just check`) and is meant to go live.
- Renovate keeps versions current (`renovate.json5`, README "Updates"). When
  you pin a version that no Renovate manager detects (a `.nix` fetch, a CR
  field), put a `# renovate: datasource=... depName=...` comment on the line
  above it. If it's a Nix fetch with a hash, also add it to
  `scripts/renovate-nix.sh`.
- comin never restarts k3s. After a change that needs it, run `just restart-k3s`
  (rolling, one node at a time) so etcd keeps quorum.
- Host facts (IPs, MACs, disks) live in `nixos/inventory.nix`. Shared modules
  live in `nixos/lib/`, and per-host config in `nixos/bare-metal/`.
- tadpole (formerly mcnug-4) runs the Home Assistant OS VM. Never wipe, restart or reconfigure the
  VM (`/var/lib/haos`, `virsh`) without the user's explicit go-ahead.
