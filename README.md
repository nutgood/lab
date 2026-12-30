# lab

Homelab v2, managed with GitOps; this repo is the source of truth for
everything except the workloads in `lab-private`.

- **NixOS** runs on every host, defined in [`nixos/`](nixos/). Installs use
  nixos-anywhere. After that, [comin](https://github.com/nlewo/comin) on each
  host pulls `main` and switches to its own configuration.
- **Kubernetes** (k3s) runs the workloads and is reconciled by Flux from
  [`kubernetes/`](kubernetes/).
- **Private workloads** live in `nutgood/lab-private`, a private repo that Flux
  applies to the same cluster
  ([`private.yaml`](kubernetes/clusters/mcnug/private.yaml)). They are never
  named here.
- **Cloud resources** (Cloudflare DNS, the tailnet policy, pocket-id clients)
  are Terraform in [`terraform/`](terraform/), planned on pull requests and
  applied from `main` by GitHub Actions, with state in Cloudflare R2 and every
  sensitive value in sops.
- **Secrets** are sops-encrypted. The repo is public, so read
  [AGENTS.md](AGENTS.md) before committing anything.

## Hardware

| host    | role                 | mgmt (2.5G)          | cluster (2x10G LACP) |
|---------|----------------------|----------------------|----------------------|
| mcnug-1 | k3s server, ceph osd | 10.90.0.11           | 10.5.0.11            |
| mcnug-2 | k3s server, ceph osd | 10.90.0.12           | 10.5.0.12            |
| mcnug-3 | k3s server, ceph osd | 10.90.0.13           | 10.5.0.13            |
| tadpole | Home Assistant OS VM | 10.0.0.16 (home LAN) | -                    |
| toady   | T3 dev box           | 10.0.0.110 (home LAN)| -                    |
| froggy  | desktop T3 dev box   | tailnet only (VM)    | -                    |
| peeper  | mx2 (SMTP forwarder) | tailnet only (Hetzner cloud VPS) | -        |

mcnug-1 to mcnug-3 are Minisforum MS-01s with 128GB RAM. The 1TB NVMe holds
NixOS (disko, ext4) and the 2TB NVMe is a raw Rook OSD.

tadpole is a headless Ryzen 7 255 mini PC (32GB) and is not in the cluster. It
runs Home Assistant OS as a libvirt VM, bridged onto the LAN (`br0`) so
discovery works. The pinned HAOS image only seeds the VM disk on first boot, and
HAOS updates itself after that. USB radios (the ZWA-2 for Z-Wave and the
Sonoff dongle for Zigbee) are passed through by vendor:product. They're listed
as `haosUsb` in [`nixos/inventory.nix`](nixos/inventory.nix). HAOS's own
address (10.0.0.94) is set inside HAOS with `ha network update`.

toady is a headless Ryzen 9 9950X desktop (192GB) on the home LAN, not in the
cluster. Its only job is T3: user `leca` connects over SSH and T3 runs itself as
a lingering systemd user service from `~/.t3`. nix-ld lets the binaries it
downloads run. One btrfs spans both 2TB NVMes (data single, metadata raid1),
and snapper takes hourly snapshots of `/home`.

froggy is a NixOS KubeVirt VM on the cluster (4 vCPU, 12GB, live-migratable
ceph disk) with the same T3 setup as toady plus a GNOME desktop over RDP. It
runs tailscale itself and is only reachable as `froggy` on the tailnet. The
install steps are in its
[`virtualmachine.yaml`](kubernetes/apps/mcnug/vms/froggy/virtualmachine.yaml).

## Layout

```
nixos/
  flake.nix                 host list, devshell
  inventory.nix             IPs, MACs, disks
  lib/                      reusable modules: common, disk, sops, tailscale, comin,
                            k3s (+cilium/flux bootstrap), ms01-network, lan-bridge, haos-vm,
                            opwan (public IPs: wireguard + bgp, on mcnug-1),
                            dev-box (T3 user, devtools),
                            agents (claude + codex: instructions, settings,
                            a home per subscription sharing sessions),
                            monitoring (journal + node metrics to the cluster)
  bare-metal/
    mcnug/common.nix        shared by the k3s nodes
    mcnug/mcnug-{1,2,3}/    per-node configuration.nix
    tadpole/                Home Assistant host
    toady/                  T3 dev box (btrfs across both disks)
  vps/peeper/               mx2, Hetzner VPS forwarding SMTP (lib/mx-edge.nix)
  vms/
    froggy/                 GNOME + T3 dev box, a KubeVirt VM
  keys/                     admin + host SSH public keys
  secrets/common.yaml       tailscale key (admin + all hosts)
  secrets/k3s.yaml          k3s token, flux age key (admin + cluster nodes)
  secrets/hosts/*.yaml      host SSH + age private keys (admin only)
kubernetes/
  clusters/mcnug/           Flux entrypoint: cluster-settings (DOMAIN etc.) + ordering
  clusters/mcnug/private.yaml
                            second Flux source: nutgood/lab-private
  apps/mcnug/               workloads, one dir per namespace (may use ${DOMAIN})
  apps/mcnug/rook-ceph/     storage operator + Ceph cluster
  apps/mcnug/operators/     cnpg, cert-manager, envoy-gateway, multus, victoria-metrics,
                            grafana-operator (CRDs apps uses)
  apps/mcnug/monitoring/    VictoriaMetrics + VictoriaLogs (data on the NAS), Grafana
  apps/mcnug/mail/          Stalwart (JMAP, pocket-id sign-in) + Bulwark webmail
  apps/mcnug/sync/          Sync API + admin and Drive (github.com/nutgood/sync)
  apps/mcnug/immich-pr/     throwaway immich instances for upstream PRs
  apps/mcnug/pi-roam/       Pi Roam (image in images/pi-roam), on the tailnet for admins
terraform/                  cloudflare DNS, tailnet policy, pocket-id clients
images/                     container images built by .github/workflows
scripts/                    install, secrets check, renovate-nix
renovate.json5              dependency updates
```

## Bootstrap chain

1. `nixos-anywhere` installs NixOS and injects the pre-generated P-384 SSH host
   key and the host's age key, so sops-nix can decrypt on first boot.
2. k3s starts as an HA etcd cluster. mcnug-1 runs `--cluster-init` and the
   others join it.
3. k3s auto-deploys Cilium (kube-proxy replacement, native routing on bond0),
   the Flux controllers, the `sops-age` secret, and a GitRepository for this
   repo.
4. Flux reconciles `kubernetes/clusters/mcnug`. That brings up the rook-ceph
   operator, then the Ceph cluster, then `kubernetes/apps/mcnug`.
5. From then on comin keeps every host on `main`.

## Day to day

```sh
nix develop ./nixos     # or direnv; also enables the pre-commit secrets check
just check              # evaluate all hosts
git push                # comin deploys hosts, Flux deploys the cluster
just restart-k3s        # rolling k3s restart (comin never restarts k3s)
just deploy mcnug-1     # push a config by hand without committing
just install mcnug-1 --wipe-ceph   # reinstall; destroys both disks
just kubeconfig
```

The default SSH key is `~/.ssh/key_nuggets_p384` (ECDSA P-384); override it with
`LAB_SSH_KEY`. Cilium and Flux are pinned in `nixos/lib/k3s.nix`.

## Updates

[Renovate](https://docs.renovatebot.com) opens a PR for every new image, chart,
action, provider and pinned release, plus a weekly `flake.lock` and
`.terraform.lock.hcl` refresh ([`renovate.json5`](renovate.json5)). Updates
wait three days after release. Renovate automerges GitHub Actions updates
itself. The repo has issues turned off, so there's no dependency dashboard.

Claude reviews every Renovate PR
([`renovate-claude`](.github/workflows/renovate-claude.yml)). Once CI finishes,
it reads the release notes for every version in the jump, checks chart values,
config and migrations against this repo, and edits `kubernetes/`, `nixos/` or
`terraform/` when the update needs a change. It then comments its verdict. When
it judges the update safe to deploy unattended and CI passes (re-run on its
fix), it squash-merges the PR. Otherwise it holds the PR and says what you need
to do. Claude runs with a read-only token, and a separate job without Claude
applies the fix, pushes and merges. Re-review a PR with
`gh workflow run renovate-claude -f pr=<number>`. The workflow needs the
`CLAUDE_CODE_OAUTH_TOKEN` Actions secret (`claude setup-token`).

Versions that no Renovate manager understands carry a
`# renovate: datasource=... depName=...` comment on the line above them.
Renovate can't recompute a Nix fetch hash, so on `renovate/*` branches the
`nix` workflow runs [`scripts/renovate-nix.sh`](scripts/renovate-nix.sh), which
refreshes those hashes and relocks changed flake inputs, then runs
`nix flake check`. After a `flake.lock` update that changes k3s, run
`just restart-k3s`.

## Ingress

- **Tailnet** (default): `ingressClassName: tailscale` gives
  `https://<name>.<tailnet>.ts.net`.
- **Public**: an HTTPRoute on Gateway `public` (`kubernetes/apps/mcnug/gateway`,
  Envoy Gateway), which holds `PUBLIC_INGRESS_V4`, an opwan address. Each host
  needs an HTTPS listener and a Certificate there (Let's Encrypt over HTTP-01
  through the gateway) and a DNS record in `local.public_hosts` in
  `terraform/cloudflare.tf`, proxied by Cloudflare. Public today: pocket-id
  (`auth.${DOMAIN}`), Stalwart's JMAP (`mail.${DOMAIN}`) and Bulwark webmail
  (`webmail.${DOMAIN}`), the Sync API (`sync.${MAIL_DOMAIN_2}`) and Drive
  (`drive.${MAIL_DOMAIN_2}`). Inbound mail has two MX: mx1 is Stalwart's SMTP
  port on its own opwan IP (`MX_INGRESS_V4`), mx2 is peeper, a hardened
  Hetzner VPS (`nixos/lib/mx-edge.nix`, `terraform/mx.tf`) that forwards port
  25 over the tailnet. Mail domains are `${DOMAIN}`, `${MAIL_DOMAIN_2}` and
  `${MAIL_DOMAIN_3}`; Stalwart sends through SMTP2GO, which `scripts/smtp2go.sh`
  keeps in line with the repo (no Terraform provider). paperless reads
  `paperless@${DOMAIN}` over IMAPS (internal CA, `kubernetes/apps/mcnug/internal-ca`).
- **Home LAN**: a pod that needs L2 on the home LAN (mDNS, AirPrint) gets a
  second interface through Multus: macvlan on `lan0`, the nodes' VLAN 1
  sub-interface, with a DHCP lease from the router. See
  `kubernetes/apps/mcnug/airprint`.

## Monitoring

Everything is in the `monitoring` namespace, built from operators: the
VictoriaMetrics operator runs the
[k8s stack](kubernetes/apps/mcnug/monitoring/victoria-metrics/helmrelease.yaml),
grafana-operator runs Grafana, and CNPG runs Grafana's database.

- **Metrics:** VMSingle keeps 90 days. VMAgent scrapes the kubelets/cAdvisor,
  the apiserver, etcd, CoreDNS, kube-state-metrics, node-exporter on every node
  and the Ceph mgr. Series nobody uses (most apiserver and client-go
  histograms, Go runtime internals, per-container cAdvisor details) are dropped
  in VMAgent before they're stored.
- **Logs:** VLSingle keeps 30 days. VLAgent collects every pod's logs, and every
  NixOS host ships its journal with `systemd-journal-upload`
  ([`nixos/lib/monitoring.nix`](nixos/lib/monitoring.nix)).
- **Hosts outside the cluster** (tadpole, toady, froggy) run node_exporter and
  vmagent, and push over the tailnet to `https://vmetrics.<tailnet>.ts.net` and
  `https://vlogs.<tailnet>.ts.net`. The k3s nodes post their journals to VLSingle's
  fixed ClusterIP `10.43.9.28`.
- **Macs** (minimac, giantmac) run node_exporter and vmagent as launchd agents
  of leca ([`nixos/lib/darwin/monitoring.nix`](nixos/lib/darwin/monitoring.nix)),
  pushing to the same `vmetrics` ingress, with the tailnet name read from
  Tailscale.app. They only report while leca is logged in. Their dashboard is
  "Node Exporter / MacOS", because Node Exporter Full is Linux-only. Their logs
  aren't shipped.
- **Storage:** both databases live on the nuggets NAS
  (`10.5.0.5:/nuggets/monitoring/{vmetrics,vlogs}`), on static NFS PVs with
  `ReadWriteOncePod`, because two writers would corrupt the data.
- **Grafana:** `https://grafana.<tailnet>.ts.net`, signing in through
  pocket-id. Members of the pocket-id group `grafana_admins` are admins, and
  everyone else is a viewer. The dashboards (Kubernetes views, Node Exporter
  Full, etcd, VictoriaMetrics/Logs, Ceph) are grafana-operator CRs. The
  operator's admin user (secret `grafana-admin-credentials`) is the
  break-glass login at `/login?disableAutoLogin`.
- **Alerts:** VMAlert evaluates the default rules and Alertmanager has no
  receivers yet, so alerts only show up in Grafana.

## Paperless and AirPrint

paperless-ngx is at `https://paperless.<tailnet>.ts.net` and logs in through
pocket-id. Members of the pocket-id group `paperless_admins` become paperless
superusers from their second login on.

Each paperless account gets its own printer, which appears on iPhones, iPads
and Macs on the home LAN as **Paperless (<account>)**. Anything printed to it is
uploaded through the add-only `airprint` account and assigned to that account
by a paperless workflow (see `kubernetes/apps/mcnug/airprint/airprint/`).
Documents are private to their owner. **Paperless (Famille)** files documents
shared with the paperless group `famille`, which every pocket-id login joins;
tags, correspondents and types are one set shared with that group
(`taxonomy-share.yaml`). nutgood is a superuser and sees everything.

## Sync and Drive

[Sync](https://github.com/nutgood/sync) runs from its own Helm chart, pinned to a
commit; both images are pinned to the digests built from it, so move the three
together ([`kubernetes/apps/mcnug/sync`](kubernetes/apps/mcnug/sync/sync/helmrelease.yaml)).
The API is at `https://sync.${MAIL_DOMAIN_2}`, Drive at
`https://drive.${MAIL_DOMAIN_2}`, and the admin console only at
`https://sync-admin.<tailnet>.ts.net/admin/`.

- **Sign-in** is pocket-id only. Members of `drive_users` get an account at their
  first sign-in, without an invitation; members of `sync_admins` get the admin
  console.
- **Storage:** metadata is in Postgres 19 (`sync-db`, 3 x 100Gi on ceph-block,
  one synchronous standby), the encrypted files are in `/nuggets/sync` on the NAS.
  Server-readable (unencrypted) spaces are plain files in `/nuggets/sync-shared`
  ([`pools.toml`](kubernetes/apps/mcnug/sync/sync/pools.toml)). Accounts default
  to a 1TiB quota.
- **Shared folder:** `/nuggets/sync-shared/files` can be one space shared with
  every Drive user. The owner creates an empty server-readable space, an admin
  offers it the "Shared" source under **Sync Admin → Users → Space storage →
  Import a folder**, and the owner approves the import in Drive (**External
  files**) and turns on **Everyone on this server**.
- **Backups:** WAL and daily base backups go to versitygw (`cnpg-sync`), both
  NFS directories to FUTO Backups at 04:00 UTC. Restore all three together, with
  the database at the time the file backups started. Users keep their own
  recovery key.
- **One API pod** writes the files. If its node dies, make sure the node is off
  before force-deleting the pod.

## Immich PR instances

`just immich-pr <n>` adds a throwaway immich that runs the images immich's CI
publishes for pull request `<n>` (`ghcr.io/immich-app/immich-*:pr-<n>`); commit
and push to deploy it. It comes up at `https://immich-pr-<n>.<tailnet>.ts.net`
in its own namespace with its own database, ML and 40Gi library on ceph-block,
and signs in through pocket-id (one client, `immich-pr`, matches every
instance). A seed job uploads ~10GB of test photos (immich's test-assets plus
Unsplash Lite photos, one album per folder, fetched once to
`/nuggets/immich-pr/test-images`) into an admin account with the pocket-id
admin's email, so their first sign-in lands there. Restart the deployments to
pull a newer `pr-<n>` image. `just immich-pr-rm <n>` removes it, and flux
deletes the namespace with everything in it. See
[`kubernetes/apps/mcnug/immich-pr`](kubernetes/apps/mcnug/immich-pr/kustomization.yaml).

## Terraform (OpenTofu)

`terraform/` is applied with [OpenTofu](https://opentofu.org) and manages the Cloudflare DNS records, the whole tailnet policy and
pocket-id's clients and groups. Nothing sensitive is in it in plain text:
credentials and the policy's identifying values are in
`terraform/secrets.sops.yaml`, and the domain, tailnet, public IP and app keys
are read from the same sops files flux uses (`terraform/sops.tf`). State is in
the R2 bucket `lab-tfstate`.

```sh
just tf plan      # scripts/tf.sh: sops exec-env + tofu init + tofu
just tf apply
```

GitHub Actions plans on pull requests and applies automatically on every push
to `main`. Its only secret
is `SOPS_AGE_KEY`, the private half of the `terraform` age key in `.sops.yaml`,
which can decrypt `terraform/*.sops.yaml` and the three kubernetes files listed
there, nothing else. To rotate it, generate a new key, replace the recipient,
`just updatekeys`, and update the secret.

The tailnet policy is `terraform/tailscale/policy.hujson.tftpl`. A value that
names a person, device or account goes in `secrets.sops.yaml` as
`policy_<name>` and appears in the template as `${<name>}`.

On a fresh pocket-id, apply the DNS record first (`just tf apply
-target=cloudflare_dns_record.public_ingress`), wait for the certificate, then
apply the rest. The first admin and passkey are made at
`https://auth.<domain>/setup`.

## Secrets

- Edit a secret in place with `sops nixos/secrets/common.yaml`.
- Add a host: generate a P-384 host key (`ssh-keygen -t ecdsa -b 384`) and an
  age key (`age-keygen`). Put both private keys in
  `nixos/secrets/hosts/<host>.yaml` as `ssh_host_ecdsa_key` and `age_key`, put
  the SSH public key in `nixos/keys/`, add the age public key to `.sops.yaml`,
  then run `just updatekeys`. sops uses separate age (X25519) keys because age
  can't use ECDSA.
- Hide a hostname: add it to `kubernetes/clusters/mcnug/cluster-settings.sops.yaml`
  and reference it as `${NAME}` under `kubernetes/apps/mcnug`.
- `scripts/check-secrets.sh` runs on every commit. Never bypass it.
