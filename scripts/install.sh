#!/usr/bin/env bash
# Wipe and install NixOS on a host with nixos-anywhere.
#   scripts/install.sh <host> [--wipe-ceph]
# --wipe-ceph also zaps the Rook OSD disk. Only use it for a fresh cluster or a
# host whose OSD has already been removed from Ceph.
set -euo pipefail

host=${1:?usage: install.sh <host> [--wipe-ceph]}
wipe_ceph=${2:-}
cd "$(dirname "$0")/.."

ip=$(nix eval --raw ".#inventory.hosts.${host}.mgmtIp")
ceph_disk=$(nix eval --raw ".#inventory.hosts.${host}.cephDisk")
key=${LAB_SSH_KEY:-$HOME/.ssh/key_nuggets}
ssh_opts=(-o IdentitiesOnly=yes -o IdentityAgent=none -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -i "$key")

extra=$(mktemp -d)
trap 'rm -rf "$extra"' EXIT
install -d -m 755 "$extra/etc/ssh"
sops decrypt --extract '["ssh_host_ed25519_key"]' "secrets/hosts/${host}.yaml" >"$extra/etc/ssh/ssh_host_ed25519_key"
chmod 600 "$extra/etc/ssh/ssh_host_ed25519_key"
cp "keys/${host}.pub" "$extra/etc/ssh/ssh_host_ed25519_key.pub"

na=(nixos-anywhere --flake ".#${host}" --target-host "root@${ip}" --build-on remote -i "$key"
  --ssh-option IdentitiesOnly=yes --ssh-option IdentityAgent=none)

"${na[@]}" --phases kexec

# leftover LVM/device-mapper from a previous OS would block disko and rook
ssh "${ssh_opts[@]}" "root@${ip}" '(vgchange -an || dmsetup remove_all -f) >/dev/null 2>&1 || true'

if [[ $wipe_ceph == --wipe-ceph ]]; then
  echo ">> zapping ${ceph_disk}"
  ssh "${ssh_opts[@]}" "root@${ip}" "set -e
    wipefs -af ${ceph_disk}
    blkdiscard -f ${ceph_disk} || dd if=/dev/zero of=${ceph_disk} bs=1M count=200 oflag=direct"
fi

"${na[@]}" --phases disko,install,reboot --extra-files "$extra"
