# M5 Ultra Mac Studio, leca's workstation. nix-darwin manages Nix, comin, the
# CLI tools, Homebrew (taps, leftover formulae, casks, App Store apps), Touch ID
# sudo, fish as the login shell and a few macOS defaults. Dotfiles stay in
# chezmoi; mise still handles per-project language versions.
#
# Bootstrap (once, as leca with sudo):
#   1. official Nix installer (multi-user)
#   2. install the age key from secrets/hosts/giantmac.yaml to /var/lib/sops-nix/key.txt
#   3. move /etc/{zshrc,bashrc,shells,nix/nix.conf} aside to *.before-nix-darwin
#   4. sudo nix run nix-darwin/nix-darwin-26.05#darwin-rebuild -- switch --flake ./nixos#giantmac
#   5. chsh -s /run/current-system/sw/bin/fish; mise reshim
# comin takes over from there.
{ pkgs, ... }:
{
  imports = [
    ./homebrew.nix
    ../../lib/agents
  ];
  # claude installs itself to ~/.local, opencode to ~/.opencode; codex is a
  # Homebrew cask
  lab.agents.installCli = false;
  # oMLX runs here
  lab.agents.omlxUrl = "http://127.0.0.1:8000/v1";

  nixpkgs.hostPlatform = "aarch64-darwin";
  networking.hostName = "giantmac";
  system.primaryUser = "leca";

  users.users.leca.home = "/Users/leca";
  nix.settings.trusted-users = [ "leca" ];

  security.pam.services.sudo_local = {
    touchIdAuth = true;
    # Touch ID inside tmux and other detached sessions
    reattach = true;
  };

  # login shell (chsh once at bootstrap); /etc/fish sets up the Nix paths
  programs.fish.enable = true;
  environment.shells = [ pkgs.fish ];

  # Maestro wants Java 17; the devtools jdk (21) stays the default java
  environment.variables.JAVA_HOME = "${pkgs.jdk17.home}";

  environment.systemPackages =
    import ../../lib/devtools-packages.nix pkgs
    ++ (with pkgs; [
      _7zz
      act
      ansible
      argocd
      bashInteractive
      btop
      cloc
      coreutils-prefixed
      cowsay
      d2
      dnsperf
      doctl
      erlang
      fio
      flyctl
      git
      gnupg
      goreleaser
      grafana-loki # logcli
      htop
      infisical
      ipatool
      iperf3
      jq
      knot-dns
      libjxl
      mkcert
      openssh
      osslsigncode
      pinentry_mac
      prometheus
      pssh
      python3Packages.keyring
      qemu
      restic
      speedtest-cli
      sshpass
      tesseract
      tilt
      unbound
      units
      watch
      wireguard-go
      wireguard-tools
      xcodegen
      yubikey-manager
    ]);

  # the current look, pinned
  system.defaults = {
    NSGlobalDomain.AppleInterfaceStyle = "Dark";
    dock.tilesize = 64;
    finder = {
      FXPreferredViewStyle = "Nlsv";
      NewWindowTarget = "Recents";
    };
  };
}
