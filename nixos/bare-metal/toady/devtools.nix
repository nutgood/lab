# Devtools for leca and the agents (shared with minimac). nix-ld runs what mise
# downloads.
{ pkgs, ... }:
{
  virtualisation.docker = {
    enable = true;
    autoPrune.enable = true;
  };

  environment.systemPackages = import ../../lib/devtools-packages.nix pkgs;
}
