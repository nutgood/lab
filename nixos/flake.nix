# Transitional: the flake moved to ../metal. Hosts' comin still pulls from
# ./nixos until they switch to a generation with repositorySubdir = "metal";
# this re-exports ../metal so that switch can happen. Delete once every host
# runs comin from metal. Keep inputs and flake.lock in sync with ../metal.
{
  description = "homelab v2 (moved to ../metal)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    # fast-moving tools stable lags on (toady's agent CLIs)
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    comin = {
      url = "github:nlewo/comin/v0.14.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/nix-darwin-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs: (import ../metal/flake.nix).outputs inputs;
}
