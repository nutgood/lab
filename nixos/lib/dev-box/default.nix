# A Linux T3 dev box (toady, froggy): user leca connects over SSH and T3
# installs and runs itself as a lingering systemd user service from ~/.t3, so
# the glibc binaries it downloads need nix-ld. The agent CLIs and devtools come
# from Nix (lib/agents), with the host's secrets in secrets/<host>.yaml.
{ ... }:
{
  imports = [
    ../agents
    ./devtools.nix
  ];

  users.users.leca = {
    isNormalUser = true;
    extraGroups = [
      "wheel"
      "docker"
    ];
    # start T3's user service at boot, without a login session
    linger = true;
    openssh.authorizedKeys.keyFiles = [ ../../keys/leca.pub ];
  };
  # checkouts live in ~/src
  systemd.tmpfiles.rules = [ "d /home/leca/src 0755 leca users -" ];
  # agents run as leca; key-only SSH
  security.sudo.wheelNeedsPassword = false;
  nix.settings.trusted-users = [ "leca" ];

  # tailnet names (quokka, froggy) resolve through MagicDNS
  lab.tailscale.acceptDns = true;

  programs.nix-ld.enable = true;
  # T3's installer puts its `t3` launcher in ~/.local/bin
  environment.localBinInPath = true;
}
