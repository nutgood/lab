{ config, lib, ... }:
{
  options.lab.tailscale.acceptDns = lib.mkEnableOption ''
    MagicDNS, to resolve *.ts.net names (tailscale ingresses). With
    systemd-resolved it only adds a split-DNS route on tailscale0; everything
    else still resolves over the LAN. Off by default: on the k3s nodes it would
    change what CoreDNS forwards to'';

  config = {
    sops.secrets.tailscale_authkey = { };

    services.tailscale = {
      enable = true;
      authKeyFile = config.sops.secrets.tailscale_authkey.path;
      extraUpFlags = [ "--ssh=false" ];
      extraSetFlags = [ "--accept-dns=${lib.boolToString config.lab.tailscale.acceptDns}" ];
    };
  };
}
