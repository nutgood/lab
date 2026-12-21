#!/usr/bin/env bash
# Wipe and install NixOS on a host with nixos-anywhere.
#   scripts/install.sh <host> [--wipe-ceph]
# --wipe-ceph also zaps the Rook OSD disk. Only use it for a fresh cluster or a
# host whose OSD has already been removed from Ceph. A host's dataDisk (part of
# its OS filesystem, e.g. toady's second btrfs device) is always zapped.
# LAB_TARGET and LAB_SSH_PORT override the address, e.g. a VM reached through
# `virtctl port-forward`.
set -euo pipefail

host=${1:?usage: install.sh <host> [--wipe-ceph]}
wipe_ceph=${2:-}
cd "$(dirname "$0")/.."

ip=${LAB_TARGET:-$(nix eval --raw "./nixos#inventory.hosts.${host}.mgmtIp")}
port=${LAB_SSH_PORT:-22}
os_disk=$(nix eval --raw "./nixos#inventory.hosts.${host}.osDisk")
key=${LAB_SSH_KEY:-$HOME/.ssh/key_nuggets_p384}
ssh_opts=(-p "$port" -o IdentitiesOnly=yes -o IdentityAgent=none -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -i "$key")

extra=$(mktemp -d)
trap 'rm -rf "$extra"' EXIT
install -d -m 755 "$extra/etc/ssh"
install -d -m 700 "$extra/var/lib/sops-nix"
sops decrypt --extract '["ssh_host_ecdsa_key"]' "nixos/secrets/hosts/${host}.yaml" >"$extra/etc/ssh/ssh_host_ecdsa_key"
sops decrypt --extract '["age_key"]' "nixos/secrets/hosts/${host}.yaml" >"$extra/var/lib/sops-nix/key.txt"
chmod 600 "$extra/etc/ssh/ssh_host_ecdsa_key" "$extra/var/lib/sops-nix/key.txt"
cp "nixos/keys/${host}.pub" "$extra/etc/ssh/ssh_host_ecdsa_key.pub"

na=(nixos-anywhere --flake "./nixos#${host}" --target-host "root@${ip}" --ssh-port "$port" --post-kexec-ssh-port "$port" --build-on remote -i "$key"
  --ssh-option IdentitiesOnly=yes --ssh-option IdentityAgent=none)
# LAB_MAX_JOBS=1 builds one derivation at a time on the target: a small cloud VPS
# builds in the installer's RAM, and parallel Go builds get OOM-killed there
[[ -z ${LAB_MAX_JOBS:-} ]] || na+=(--option max-jobs "$LAB_MAX_JOBS" --option cores 2)

# LAB_SKIP_KEXEC=1 resumes on a host that is already in the installer
[[ -n ${LAB_SKIP_KEXEC:-} ]] || "${na[@]}" --phases kexec

zap() {
  ssh "${ssh_opts[@]}" "root@${ip}" "set -e
    wipefs -af $1
    blkdiscard -f $1 || dd if=/dev/zero of=$1 bs=1M count=200 oflag=direct"
}

# Leftover LVM/device-mapper would block the wipe. Stale signatures (e.g. a ceph
# bluestore label) make disko skip mkfs, so the OS disk is always fully zapped.
ssh "${ssh_opts[@]}" "root@${ip}" 'umount -R /mnt 2>/dev/null; (vgchange -an || dmsetup remove_all -f) >/dev/null 2>&1; true'
echo ">> zapping ${os_disk}"
zap "$os_disk"

data_disk=$(nix eval --raw "./nixos#inventory.hosts.${host}.dataDisk" 2>/dev/null || true)
if [[ -n $data_disk ]]; then
  echo ">> zapping ${data_disk}"
  zap "$data_disk"
fi

if [[ $wipe_ceph == --wipe-ceph ]]; then
  ceph_disk=$(nix eval --raw "./nixos#inventory.hosts.${host}.cephDisk")
  echo ">> zapping ${ceph_disk}"
  zap "$ceph_disk"
fi

"${na[@]}" --phases disko,install,reboot --extra-files "$extra"
