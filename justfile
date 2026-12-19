set positional-arguments

key := env("LAB_SSH_KEY", env("HOME") / ".ssh/key_nuggets_p384")
# nixos-rebuild puts ssh control sockets in TMPDIR; nix develop on macOS makes it too long
export TMPDIR := "/tmp"
export NIX_SSHOPTS := "-o IdentitiesOnly=yes -o IdentityAgent=none -i " + key

default:
    @just --list

hosts := "mcnug-1 mcnug-2 mcnug-3 tadpole toady froggy"
k3s_hosts := "mcnug-1 mcnug-2 mcnug-3"

# evaluate every host
check:
    nix flake check ./metal --no-build

# wipe + install a host (add --wipe-ceph for a fresh OSD disk)
install host *flags:
    scripts/install.sh {{host}} {{flags}}

# build on the host and switch
deploy host:
    nixos-rebuild switch --flake ./metal#{{host}} \
      --target-host root@$(nix eval --raw ./metal#inventory.hosts.{{host}}.mgmtIp) \
      --build-host root@$(nix eval --raw ./metal#inventory.hosts.{{host}}.mgmtIp)

deploy-all:
    for h in {{hosts}}; do just deploy $h; done

# rolling k3s restart (comin never restarts k3s); one node at a time, waits for Ready
restart-k3s *nodes:
    #!/usr/bin/env bash
    set -euo pipefail
    for h in ${@:-{{k3s_hosts}}}; do
      ip=$(nix eval --raw ./metal#inventory.hosts.$h.mgmtIp)
      echo ">> restarting k3s on $h"
      ssh $NIX_SSHOPTS root@$ip "systemctl restart k3s && sleep 10 && k3s kubectl wait node/$h --for=condition=Ready --timeout=5m"
    done

# OpenTofu on terraform/ with its sops credentials, e.g. `just tf plan`
tf *args:
    scripts/tf.sh "$@"

# scan staged changes for secrets (also runs as the pre-commit hook)
check-secrets:
    scripts/check-secrets.sh

# enable the repo's git hooks
hooks:
    git config core.hooksPath .githooks

# fetch an admin kubeconfig to ./kubeconfig (gitignored)
kubeconfig host="mcnug-1":
    ssh $NIX_SSHOPTS root@$(nix eval --raw ./metal#inventory.hosts.{{host}}.mgmtIp) cat /etc/rancher/k3s/k3s.yaml \
      | sed "s/127.0.0.1/$(nix eval --raw ./metal#inventory.hosts.{{host}}.mgmtIp)/" > kubeconfig
    chmod 600 kubeconfig

# re-encrypt every secret after changing .sops.yaml recipients
updatekeys:
    find metal/secrets kubernetes -name '*.yaml' -exec grep -l '^sops:' {} + | xargs -n1 sops updatekeys -y
