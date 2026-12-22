# froggy: NixOS desktop dev box, a KubeVirt VM on the mcnug cluster
# (kubernetes/apps/mcnug/vms/froggy). GNOME over RDP (desktop.nix), plus T3,
# the agent CLIs and devtools like toady (lib/dev-box). It joins the tailnet
# itself, like every host, and is reached as `froggy` there.
{
  lib,
  modulesPath,
  ...
}:
{
  imports = [
    (modulesPath + "/profiles/qemu-guest.nix")
    ../../lib/disk.nix
    ../../lib/dev-box
    ./desktop.nix
  ];

  services.qemuGuest.enable = true;

  # one shared login: claude and codex go through cliproxyapi (quokka)
  lab.agents = {
    quokka = true;
    accounts = [ ];
  };

  # KubeVirt masquerade: DHCP from the pod network, cluster DNS. networkd
  # only; GNOME would also turn on NetworkManager for the same NIC.
  networking = {
    useNetworkd = true;
    useDHCP = false;
    networkmanager.enable = false;
    firewall.enable = true;
  };
  systemd.network = {
    enable = true;
    networks."10-pod" = {
      matchConfig.Name = "en*";
      networkConfig.DHCP = "ipv4";
      linkConfig.RequiredForOnline = "routable";
    };
  };

  # a desktop: let GNOME set the time zone
  time.timeZone = lib.mkForce null;

  # GDM and RDP log in with a password (secrets/froggy.yaml); SSH stays key-only
  sops.secrets.desktop_password_hash = {
    sopsFile = ../../secrets/froggy.yaml;
    neededForUsers = true;
  };
  users.users.leca.hashedPasswordFile = "/run/secrets-for-users/desktop_password_hash";
}
