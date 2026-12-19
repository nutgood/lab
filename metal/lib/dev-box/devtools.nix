# Devtools for leca and the agents (the package list is shared with minimac).
# nix-ld runs what mise downloads.
{ pkgs, ... }:
{
  virtualisation.docker = {
    enable = true;
    autoPrune.enable = true;
  };

  environment.systemPackages = import ../devtools-packages.nix pkgs;
}
