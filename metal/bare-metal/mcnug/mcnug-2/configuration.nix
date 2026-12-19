# Per-host overrides. Cluster-wide config is in ../common.nix, facts in
# ../../../inventory.nix.
{ ... }:
{
  imports = [ ../common.nix ];
}
