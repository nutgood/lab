# Devtools for leca and the agents, mirroring the admin's workstation. mise
# covers per-project versions beyond these (nix-ld runs what it downloads).
{ pkgs, ... }:
{
  virtualisation.docker = {
    enable = true;
    autoPrune.enable = true;
  };

  environment.systemPackages = with pkgs; [
    # languages and toolchains
    bun
    deno
    gcc
    go
    jdk21
    nodejs
    pnpm
    python3
    rustup
    uv
    pipx
    mise

    # build
    autoconf
    automake
    buf
    cmake
    gnumake
    libtool
    ninja
    pkg-config
    protobuf

    # shell and cli
    bat
    chezmoi
    curl
    fd
    file
    fish
    fzf
    gh
    git-filter-repo
    git-lfs
    glab
    go-task
    just
    lsof
    ripgrep
    sqlite
    postgresql
    tmux
    tree
    unzip
    wget
    yq-go
    zip

    # debugging and linting
    actionlint
    gdb
    golangci-lint
    shellcheck
    strace

    # infra
    age
    cloudflared
    fluxcd
    k3d
    kind
    kubeconform
    kubectl
    kubectx
    kubernetes-helm
    kustomize
    opentofu
    sops

    # network
    grpcurl
    mtr
    nmap
    socat

    # media and docs
    ffmpeg
    graphviz
    poppler-utils
  ];
}
