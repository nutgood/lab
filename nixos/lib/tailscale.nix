{ config, ... }:
{
  sops.secrets.tailscale_authkey = { };

  services.tailscale = {
    enable = true;
    authKeyFile = config.sops.secrets.tailscale_authkey.path;
    extraUpFlags = [ "--ssh=false" ];
    # Don't let MagicDNS take over resolv.conf; hosts use LAN DNS.
    extraSetFlags = [ "--accept-dns=false" ];
  };
}
