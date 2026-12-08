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
| mcnug-4 | Home Assistant OS VM    | 10.0.0.16 (LAN), HAOS 10.0.0.94 | - |

Minisforum MS-01, 128GB RAM. The 1TB NVMe holds NixOS (disko, ext4). The 2TB
NVMe is a raw Rook OSD. Host facts are in [`hosts/inventory.nix`](hosts/inventory.nix).

mcnug-4 is a headless Ryzen 7 255 mini PC (32GB) on the home LAN. It is not in
the cluster. It runs Home Assistant OS as a libvirt VM bridged onto the LAN
(`br0`), so discovery works. The pinned HAOS image only seeds the VM disk on
first boot, and HAOS updates itself after that. To pass through USB radios, add
them to `usb` in [`hosts/roles/haos/haos.nix`](hosts/roles/haos/haos.nix).
Both addresses are static: the host is set in `hosts/roles/haos/network.nix`, and
HAOS imports a NetworkManager profile from a `CONFIG` disk. Keep 10.0.0.16 and
10.0.0.94 out of the router's DHCP pool.

## Layout

```
flake.nix               nixos configs + devshell
hosts/inventory.nix     IPs, MACs, disks, role per host
hosts/common/           base for every host (disko, ssh, nix, tailscale, sops)
hosts/roles/k3s/        MS-01 bond network + k3s/cilium/flux
hosts/roles/haos/       LAN bridge + Home Assistant OS VM
hosts/<host>/           per-host overrides
keys/                   admin + host SSH public keys
secrets/common.yaml     tailscale key (admin + all hosts)
secrets/k3s.yaml        k3s token, flux age key (admin + cluster nodes)
secrets/hosts/*.yaml    host SSH private keys (admin only)
kubernetes/flux/        what Flux applies; cluster-settings.sops.yaml holds DOMAIN etc.
kubernetes/infrastructure/  rook-ceph operator + cluster
kubernetes/apps/        workloads (may use ${DOMAIN})
```

## Bootstrap chain

1. `nixos-anywhere` installs NixOS and injects the pre-generated P-384 SSH host
   key and the host's age key, so sops-nix can decrypt on first boot.
2. k3s starts as an HA etcd cluster. mcnug-1 runs `--cluster-init` and the
   others join it.
3. k3s auto-deploys Cilium (kube-proxy replacement, native routing on bond0),
   the Flux controllers, the `sops-age` secret, and a GitRepository pointing at
   this repo.
4. Flux reconciles `kubernetes/flux`, which brings up rook-ceph, then the Ceph
   cluster, then apps.

Cilium and Flux are pinned in `hosts/roles/k3s/k3s.nix`. Bump them there and run
`just deploy-all`.

## Usage

```sh
nix develop            # or direnv
just check             # evaluate all hosts
just install mcnug-1 --wipe-ceph   # destroys both disks
just deploy mcnug-1
just kubeconfig
```

The default SSH key is `~/.ssh/key_nuggets_p384` (ECDSA P-384); override it with `LAB_SSH_KEY`.

## Secrets

- Edit a secret: `sops secrets/common.yaml`
- Add a host: generate a P-384 host key (`ssh-keygen -t ecdsa -b 384`) and
  an age key (`age-keygen`). Put both private keys in
  `secrets/hosts/<host>.yaml` as `ssh_host_ecdsa_key` and `age_key`, put the SSH
  public key in `keys/`, add the age public key to `.sops.yaml`, then run
  `just updatekeys`. SSH keys are P-384. sops uses separate age (X25519) keys
  because age can't use ECDSA.
- Hide a hostname: add it to `kubernetes/flux/cluster-settings.sops.yaml` and
  reference it as `${NAME}` under `kubernetes/apps`.
