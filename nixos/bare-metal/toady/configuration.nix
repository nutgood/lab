# Headless dev box on the home LAN; its only job is T3. leca connects over SSH
# and T3 installs and runs itself as a systemd user service from ~/.t3, so the
# glibc binaries it (and the agents) download need nix-ld.
{
  host,
  inventory,
  pkgs,
  ...
}:
let
  lan = inventory.network.lan;
in
{
  imports = [ ./disk.nix ];

  boot.kernelModules = [ "kvm-amd" ];
  hardware.cpu.amd.updateMicrocode = true;

  networking = {
    useNetworkd = true;
    useDHCP = false;
    nameservers = lan.nameservers;
    firewall.enable = true;
  };

  systemd.network = {
    enable = true;
    networks."10-lan" = {
      matchConfig.PermanentMACAddress = host.mgmtMac;
      address = [ "${host.mgmtIp}/${toString lan.prefixLength}" ];
      routes = [ { Gateway = lan.gateway; } ];
      networkConfig.IPv6AcceptRA = true;
      linkConfig.RequiredForOnline = "routable";
    };
  };

  services.btrfs.autoScrub = {
    enable = true;
    fileSystems = [ "/" ];
  };

  # Hourly read-only snapshots of /home (in /home/.snapshots), for rolling back
  # what an agent broke.
  services.snapper.configs.home = {
    SUBVOLUME = "/home";
    ALLOW_USERS = [ "leca" ];
    TIMELINE_CREATE = true;
    TIMELINE_CLEANUP = true;
    TIMELINE_LIMIT_HOURLY = 24;
    TIMELINE_LIMIT_DAILY = 7;
    TIMELINE_LIMIT_WEEKLY = 4;
    TIMELINE_LIMIT_MONTHLY = 0;
    TIMELINE_LIMIT_YEARLY = 0;
  };

  users.users.leca = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
    # start T3's user service at boot, without a login session
    linger = true;
    openssh.authorizedKeys.keyFiles = [ ../../keys/leca.pub ];
  };
  # leca has no password; key-only SSH
  security.sudo.wheelNeedsPassword = false;
  nix.settings.trusted-users = [ "leca" ];

  programs.nix-ld.enable = true;

  environment.systemPackages = with pkgs; [
    curl
    fd
    gcc
    gh
    gnumake
    nodejs
    python3
    ripgrep
    tmux
    unzip
    uv
    wget
  ];
}
