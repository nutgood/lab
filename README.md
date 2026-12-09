# lab

Homelab v2, managed with GitOps; this repo is the single source of truth.

- **NixOS** runs on every host, defined in [`nixos/`](nixos/). Installs use
  nixos-anywhere. After that, [comin](https://github.com/nlewo/comin) on each
  host pulls `main` and switches to its own configuration.
- **Kubernetes** (k3s) runs the workloads and is reconciled by Flux from
  [`kubernetes/`](kubernetes/).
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

## Layout

```
nixos/
  flake.nix                 host list, devshell
  inventory.nix             IPs, MACs, disks
  lib/                      reusable modules: common, disk, sops, tailscale, comin,
                            k3s (+cilium/flux bootstrap), ms01-network, lan-bridge, haos-vm,
                            opwan (public IPs: wireguard + bgp, on mcnug-1)
  bare-metal/
    mcnug/common.nix        shared by the k3s nodes
    mcnug/mcnug-{1,2,3}/    per-node configuration.nix
    tadpole/                Home Assistant host
    toady/                  T3 dev box (btrfs across both disks)
  keys/                     admin + host SSH public keys
  secrets/common.yaml       tailscale key (admin + all hosts)
  secrets/k3s.yaml          k3s token, flux age key (admin + cluster nodes)
  secrets/hosts/*.yaml      host SSH + age private keys (admin only)
kubernetes/
  clusters/mcnug/           Flux entrypoint: cluster-settings (DOMAIN etc.) + ordering
  apps/mcnug/               workloads, one dir per namespace (may use ${DOMAIN})
  apps/mcnug/rook-ceph/     storage operator + Ceph cluster
scripts/                    install, secrets check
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
