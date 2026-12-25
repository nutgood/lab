# Headless dev box on the home LAN; its only job is T3 (lib/dev-box).
{
  host,
  inventory,
  ...
}:
let
  lan = inventory.network.lan;
in
{
  imports = [
    ./disk.nix
    ../../lib/dev-box
    ./git.nix
    ./ssh.nix
  ];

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
}
