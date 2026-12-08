{
  description = "homelab v2";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      disko,
      sops-nix,
      ...
    }:
    let
      inherit (nixpkgs) lib;
      inventory = import ./hosts/inventory.nix;
      forAllSystems = lib.genAttrs [
        "aarch64-darwin"
        "x86_64-linux"
        "aarch64-linux"
      ];
    in
    {
      inherit inventory;

      nixosConfigurations = lib.mapAttrs (
        name: host:
        lib.nixosSystem {
          specialArgs = { inherit inventory host; };
          modules = [
            disko.nixosModules.disko
            sops-nix.nixosModules.sops
            ./hosts/common
            ./hosts/roles/${host.role}
            ./hosts/${name}
            { networking.hostName = name; }
          ];
        }
      ) inventory.hosts;

      devShells = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          default = pkgs.mkShellNoCC {
            packages = with pkgs; [
              age
              cilium-cli
              fluxcd
              just
              kubectl
              kubernetes-helm
              nixos-anywhere
              nixos-rebuild-ng
              sops
            ];
            shellHook = ''
              export SOPS_AGE_KEY_FILE=''${SOPS_AGE_KEY_FILE:-$HOME/.config/sops/age/keys.txt}
              [ -f kubeconfig ] && export KUBECONFIG=$PWD/kubeconfig
            '';
          };
        }
      );

      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt-tree);
    };
}
