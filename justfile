set positional-arguments

key := env("LAB_SSH_KEY", env("HOME") / ".ssh/key_nuggets_p384")
# nixos-rebuild puts ssh control sockets in TMPDIR; nix develop on macOS makes it too long
export TMPDIR := "/tmp"
export NIX_SSHOPTS := "-o IdentitiesOnly=yes -o IdentityAgent=none -i " + key

default:
    @just --list

hosts := "mcnug-1 mcnug-2 mcnug-3 mcnug-4"

# evaluate every host
check:
    nix flake check --no-build

# wipe + install a host (add --wipe-ceph for a fresh OSD disk)
install host *flags:
    scripts/install.sh {{host}} {{flags}}

# build on the host and switch
deploy host:
    nixos-rebuild switch --flake .#{{host}} \
      --target-host root@$(nix eval --raw .#inventory.hosts.{{host}}.mgmtIp) \
      --build-host root@$(nix eval --raw .#inventory.hosts.{{host}}.mgmtIp)

deploy-all:
    for h in {{hosts}}; do just deploy $h; done

# fetch an admin kubeconfig to ./kubeconfig (gitignored)
kubeconfig host="mcnug-1":
    ssh $NIX_SSHOPTS root@$(nix eval --raw .#inventory.hosts.{{host}}.mgmtIp) cat /etc/rancher/k3s/k3s.yaml \
      | sed "s/127.0.0.1/$(nix eval --raw .#inventory.hosts.{{host}}.mgmtIp)/" > kubeconfig
    chmod 600 kubeconfig

# re-encrypt every secret after changing .sops.yaml recipients
updatekeys:
    find secrets kubernetes -name '*.yaml' -exec grep -l '^sops:' {} + | xargs -n1 sops updatekeys -y
