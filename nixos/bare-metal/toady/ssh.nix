# leca's SSH to minimac with toady's own key (secrets/toady.yaml, authorized in
# minimac's configuration.nix) and minimac's pinned host key: `ssh minimac`
# goes directly over the LAN, `ssh minimac-ts` over the tailnet (MagicDNS).
{ config, inventory, ... }:
let
  user = "leca";
in
{
  sops.secrets.minimac_ssh_key = {
    sopsFile = ../../secrets/toady.yaml;
    owner = user;
  };

  programs.ssh = {
    knownHosts.minimac.publicKeyFile = ../../keys/minimac.pub;
    extraConfig = ''
      Host minimac minimac-ts
        User ${user}
        IdentityFile ${config.sops.secrets.minimac_ssh_key.path}
        IdentitiesOnly yes
        HostKeyAlias minimac
      Host minimac
        HostName ${inventory.hosts.minimac.mgmtIp}
      Host minimac-ts
        HostName minimac
    '';
  };
}
