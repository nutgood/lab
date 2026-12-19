# GNOME, reached over RDP through GDM's remote login: gnome-remote-desktop's
# system daemon serves the GDM greeter, and the session is handed over to
# leca's own daemon after login. RDP asks for its own credentials first
# (leca + the desktop password), then GDM asks for leca's password.
# RDP is only open on the tailnet.
{
  config,
  lib,
  pkgs,
  nixpkgs-unstable,
  ...
}:
let
  grd = "/var/lib/gnome-remote-desktop";
  unstable = import nixpkgs-unstable {
    inherit (pkgs.stdenv.hostPlatform) system;
    config.allowUnfreePredicate = p: lib.getName p == "vscode";
  };
in
{
  services.displayManager.gdm = {
    enable = true;
    # a VM: never suspend at the login screen
    autoSuspend = false;
  };
  services.desktopManager.gnome.enable = true;
  services.gnome.gnome-remote-desktop.enable = true;
  # NixOS ignores the unit's [Install] section
  systemd.services.gnome-remote-desktop.wantedBy = [ "graphical.target" ];

  sops.secrets.desktop_password.sopsFile = ../../secrets/froggy.yaml;

  # Configure the system daemon: self-signed TLS (generated once) and the RDP
  # credentials. grdctl talks to gnome-remote-desktop-configuration over D-Bus
  # and starts the daemon through pkexec (a setuid wrapper). The daemon only
  # reads its config at startup, so it's restarted at the end. Not ordered
  # before it: `grdctl rdp enable` starts it and would wait on this unit.
  systemd.services.gnome-remote-desktop-setup = {
    description = "Configure GNOME Remote Desktop system RDP";
    wantedBy = [ "graphical.target" ];
    after = [ "dbus.service" ];
    path = [
      "/run/wrappers"
      config.systemd.package
      pkgs.gnome-remote-desktop
      pkgs.openssl
    ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      if [ ! -s ${grd}/rdp-tls.key ]; then
        openssl req -x509 -newkey rsa:4096 -sha256 -days 3650 -nodes \
          -subj "/CN=${config.networking.hostName}" \
          -keyout ${grd}/rdp-tls.key -out ${grd}/rdp-tls.crt
        chown gnome-remote-desktop:gnome-remote-desktop ${grd}/rdp-tls.key ${grd}/rdp-tls.crt
        chmod 600 ${grd}/rdp-tls.key
      fi
      grdctl --system rdp set-tls-key ${grd}/rdp-tls.key
      grdctl --system rdp set-tls-cert ${grd}/rdp-tls.crt
      grdctl --system rdp set-credentials leca "$(cat ${config.sops.secrets.desktop_password.path})"
      grdctl --system rdp enable
      systemctl restart gnome-remote-desktop.service
    '';
  };

  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 3389 ];

  programs.firefox.enable = true;
  environment.systemPackages = [
    pkgs.ghostty
    unstable.vscode
  ];
}
