# lab

Homelab v2. Everything lives here: hosts, network, k3s, Cilium, Rook-Ceph and
workloads. Secrets are sops-encrypted. Real hostnames and domains stay in
encrypted secrets and are substituted in by Flux.

## Hardware

| host    | role                    | mgmt (2.5G) | cluster (2x10G LACP) |
|---------|-------------------------|-------------|----------------------|
| mcnug-1 | k3s server, ceph osd    | 10.90.0.11  | 10.5.0.11            |
| mcnug-2 | k3s server, ceph osd    | 10.90.0.12  | 10.5.0.12            |
| mcnug-3 | k3s server, ceph osd    | 10.90.0.13  | 10.5.0.13            |
| mcnug-4 | Home Assistant OS VM    | TBD         | TBD                  |

Minisforum MS-01, 128GB RAM. The 1TB NVMe holds NixOS (disko, ext4). The 2TB
NVMe is a raw Rook OSD. Host facts are in [`hosts/inventory.nix`](hosts/inventory.nix).

## Layout

```
flake.nix               nixos configs + devshell
hosts/inventory.nix     IPs, MACs, disks
hosts/common/           shared NixOS modules (disko, network, k3s, tailscale, sops)
hosts/<host>/           per-host overrides
keys/                   admin + host SSH public keys
secrets/common.yaml     k3s token, tailscale key, flux age key (admin + hosts)
secrets/hosts/*.yaml    host SSH private keys (admin only)
kubernetes/flux/        what Flux applies; cluster-settings.sops.yaml holds DOMAIN etc.
kubernetes/infrastructure/  rook-ceph operator + cluster
kubernetes/apps/        workloads (may use ${DOMAIN})
```

## Bootstrap chain

1. `nixos-anywhere` installs NixOS and injects the pre-generated SSH host key,
   so sops-nix can decrypt on first boot.
2. k3s starts as an HA etcd cluster. mcnug-1 runs `--cluster-init` and the
   others join it.
3. k3s auto-deploys Cilium (kube-proxy replacement, native routing on bond0),
   the Flux controllers, the `sops-age` secret, and a GitRepository pointing at
   this repo.
4. Flux reconciles `kubernetes/flux`, which brings up rook-ceph, then the Ceph
   cluster, then apps.

Cilium and Flux are pinned in `hosts/common/k3s.nix`. Bump them there and run
`just deploy-all`.

## Usage

```sh
nix develop            # or direnv
just check             # evaluate all hosts
just install mcnug-1 --wipe-ceph   # destroys both disks
just deploy mcnug-1
just kubeconfig
```

The default SSH key is `~/.ssh/key_nuggets`; override it with `LAB_SSH_KEY`.

## Secrets

- Edit a secret: `sops secrets/common.yaml`
- Add a host: generate an ed25519 key, put the private key in
  `secrets/hosts/<host>.yaml` and the public key in `keys/`, add
  `ssh-to-age < keys/<host>.pub` to `.sops.yaml`, then run `just updatekeys`.
- Hide a hostname: add it to `kubernetes/flux/cluster-settings.sops.yaml` and
  reference it as `${NAME}` under `kubernetes/apps`.
