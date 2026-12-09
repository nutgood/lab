# Per-host overrides. Cluster-wide config is in ../common.nix, facts in
# ../../../inventory.nix.
{ ... }:
{
  imports = [
    ../common.nix
    # holds the opwan tunnel + BGP session for the cluster's public IPs
    ../../../lib/opwan.nix
  ];
}
