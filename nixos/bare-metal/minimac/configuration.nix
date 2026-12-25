# M4 Mac mini on the home LAN (leca's own Mac, also a T3 dev box like toady).
# nix-darwin manages Nix, comin, leca's SSH key, power, and the devtools and
# agent CLIs (lib/agents). Apps, Tailscale.app, dotfiles and leca's own git
# setup are left alone. T3 installs and runs itself as a launchd agent from ~/.t3.
#
# Bootstrap (once, as an admin with sudo):
#   1. official Nix installer (multi-user)
#   2. install the age key from secrets/hosts/minimac.yaml to /var/lib/sops-nix/key.txt
#   3. move /etc/{zshrc,bashrc,nix/nix.conf} aside to *.before-nix-darwin
#   4. sudo nix run nix-darwin/nix-darwin-26.05#darwin-rebuild -- switch --flake ./nixos#minimac
# comin takes over from there.
{ pkgs, ... }:
{
  imports = [
    ../../lib/agents
  ];

  nixpkgs.hostPlatform = "aarch64-darwin";
  networking.hostName = "minimac";
  system.primaryUser = "leca";

  users.users.leca = {
    home = "/Users/leca";
    openssh.authorizedKeys.keyFiles = [
      ../../keys/leca.pub
      # toady's leca (bare-metal/toady/ssh.nix)
      ../../keys/leca-toady.pub
    ];
  };
  nix.settings.trusted-users = [ "leca" ];
  # sudo without a password, like toady (agents and T3 run as leca)
  security.sudo.extraConfig = ''
    leca ALL=(ALL) NOPASSWD: ALL
  '';

  # always on, like a server
  power = {
    sleep.computer = "never";
    restartAfterPowerFailure = true;
  };

  environment.systemPackages =
    import ../../lib/devtools-packages.nix pkgs
    ++ (with pkgs; [
      btop
      git
      htop
      jq
    ]);

  # BambuStudio never rotates its debug logs away; they had grown to 40 GB
  launchd.user.agents.bambu-log-prune.serviceConfig = {
    ProgramArguments = [
      "/usr/bin/find"
      "/Users/leca/Library/Application Support/BambuStudio/log"
      "-type"
      "f"
      "-mtime"
      "+3"
      "-delete"
    ];
    StartCalendarInterval = [
      {
        Hour = 4;
        Minute = 30;
      }
    ];
  };
}
