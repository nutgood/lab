{
  description = "homelab v2";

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
      # else its own nixpkgs-unstable node takes the name "nixpkgs" in
      # flake.lock, and Renovate reads that as our nixpkgs branch
      inputs.treefmt-nix.inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/nix-darwin-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      nixpkgs-unstable,
      disko,
      sops-nix,
      comin,
      nix-darwin,
      ...
    }:
    let
      inherit (nixpkgs) lib;
      inventory = import ./inventory.nix;

      # host -> its configuration.nix; facts for each live in ./inventory.nix
      hosts = {
        mcnug-1 = ./bare-metal/mcnug/mcnug-1/configuration.nix;
        mcnug-2 = ./bare-metal/mcnug/mcnug-2/configuration.nix;
        mcnug-3 = ./bare-metal/mcnug/mcnug-3/configuration.nix;
        tadpole = ./bare-metal/tadpole/configuration.nix;
        toady = ./bare-metal/toady/configuration.nix;
        # KubeVirt VMs on the mcnug cluster
        froggy = ./vms/froggy/configuration.nix;
        # public MX hosts on cloud VPSes
        bullfrog = ./vps/bullfrog/configuration.nix;
        peeper = ./vps/peeper/configuration.nix;
      };
      # nix-darwin hosts (Macs); facts for each live in ./inventory.nix too
      darwinHosts = {
        minimac = ./bare-metal/minimac/configuration.nix;
        giantmac = ./bare-metal/giantmac/configuration.nix;
      };
      forAllSystems = lib.genAttrs [
        "aarch64-darwin"
        "x86_64-linux"
        "aarch64-linux"
      ];
    in
    {
      inherit inventory;

      nixosConfigurations = lib.mapAttrs (
        name: configuration:
        lib.nixosSystem {
          specialArgs = {
            inherit inventory nixpkgs-unstable;
            host = inventory.hosts.${name};
          };
          modules = [
            disko.nixosModules.disko
            sops-nix.nixosModules.sops
            comin.nixosModules.comin
            ./lib/common.nix
            configuration
            { networking.hostName = name; }
          ];
        }
      ) hosts;

      darwinConfigurations = lib.mapAttrs (
        name: configuration:
        nix-darwin.lib.darwinSystem {
          specialArgs = {
            inherit inventory nixpkgs-unstable;
            host = inventory.hosts.${name};
          };
          modules = [
            sops-nix.darwinModules.sops
            comin.darwinModules.comin
            ./lib/darwin/common.nix
            configuration
          ];
        }
      ) darwinHosts;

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
              gitleaks
              just
              kubectl
              kubernetes-helm
              nixos-anywhere
              nixos-rebuild-ng
              opentofu
              sops
            ];
            shellHook = ''
              export SOPS_AGE_KEY_FILE=''${SOPS_AGE_KEY_FILE:-$HOME/.config/sops/age/keys.txt}
              [ -f kubeconfig ] && export KUBECONFIG=$PWD/kubeconfig
              # public repo: always run the secrets check before commits
              git config core.hooksPath .githooks
            '';
          };
        }
      );

      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt-tree);
    };
}
